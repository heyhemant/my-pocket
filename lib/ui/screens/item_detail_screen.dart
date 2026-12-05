import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'package:temp_wallet/models/wallet_item.dart';
import 'package:temp_wallet/services/metadata_extractor.dart';
import 'package:temp_wallet/state/wallet_controller.dart';
import 'package:temp_wallet/ui/theme.dart';
import 'package:temp_wallet/ui/widgets/wallet_card.dart';

class ItemDetailScreen extends StatefulWidget {
  const ItemDetailScreen({
    super.key,
    required this.item,
    required this.controller,
    this.startInTicketMode = false,
  });

  final WalletItem item;
  final WalletController controller;
  final bool startInTicketMode;

  @override
  State<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends State<ItemDetailScreen> {
  late WalletItem _item;
  bool _ticketMode = false;
  bool _showOriginalInTicketMode = false;
  bool _brightnessBoosted = false;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
    if (widget.startInTicketMode) {
      _setTicketMode(true);
    }
  }

  Future<void> _setTicketMode(bool enable) async {
    setState(() {
      _ticketMode = enable;
      if (!enable) _showOriginalInTicketMode = false;
    });

    try {
      if (enable && !_brightnessBoosted) {
        await ScreenBrightness.instance.setApplicationScreenBrightness(1.0);
        _brightnessBoosted = true;
      } else if (!enable && _brightnessBoosted) {
        await ScreenBrightness.instance.resetApplicationScreenBrightness();
        _brightnessBoosted = false;
      }
    } catch (_) {
      // Brightness plugin may be unsupported in unit tests or certain desktops.
    }
  }

  @override
  void dispose() {
    if (_brightnessBoosted) {
      ScreenBrightness.instance
          .resetApplicationScreenBrightness()
          .catchError((_) {});
    }
    super.dispose();
  }

  Future<void> _editMetadata() async {
    final titleCtrl = TextEditingController(text: _item.title);
    final venueCtrl = TextEditingController(text: _item.venueOrDetail ?? '');
    var category = _item.category;
    DateTime? eventDate = _item.eventDateTime;

    final saved = await showModalBottomSheet<WalletItem>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.viewInsetsOf(ctx).bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Edit Details',
                      style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Title',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: venueCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Seat / Gate / Venue / PNR',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: WalletCategory.values.map((cat) {
                        return ChoiceChip(
                          label: Text(cat.label),
                          selected: category == cat,
                          onSelected: (_) =>
                              setModalState(() => category = cat),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: () async {
                            final now = DateTime.now();
                            final initial = eventDate ?? now;
                            final pickedDate = await showDatePicker(
                              context: ctx,
                              initialDate: initial,
                              firstDate: now.subtract(const Duration(days: 30)),
                              lastDate: now.add(const Duration(days: 365)),
                            );
                            if (pickedDate == null || !ctx.mounted) return;
                            final pickedTime = await showTimePicker(
                              context: ctx,
                              initialTime: TimeOfDay.fromDateTime(initial),
                            );
                            final t =
                                pickedTime ?? TimeOfDay.fromDateTime(initial);
                            setModalState(() {
                              eventDate = DateTime(
                                pickedDate.year,
                                pickedDate.month,
                                pickedDate.day,
                                t.hour,
                                t.minute,
                              );
                            });
                          },
                          icon: const Icon(Icons.event_rounded, size: 16),
                          label: Text(
                            eventDate == null
                                ? 'Set Event Time'
                                : DateFormat(
                                    'd MMM yyyy · h:mm a',
                                  ).format(eventDate!),
                          ),
                        ),
                        if (eventDate != null)
                          IconButton(
                            onPressed: () =>
                                setModalState(() => eventDate = null),
                            icon: const Icon(Icons.clear_rounded),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () {
                          final updated = _item.copyWith(
                            title: titleCtrl.text.trim().isEmpty
                                ? _item.title
                                : titleCtrl.text.trim(),
                            category: category,
                            venueOrDetail: venueCtrl.text.trim().isEmpty
                                ? null
                                : venueCtrl.text.trim(),
                            clearVenueOrDetail: venueCtrl.text.trim().isEmpty,
                            eventDateTime: eventDate,
                            clearEventDateTime: eventDate == null,
                            expiresAt: MetadataExtractor.computeDefaultExpiry(
                              createdAt: _item.createdAt,
                              eventDateTime: eventDate,
                            ),
                          );
                          Navigator.pop(ctx, updated);
                        },
                        child: const Text('Save Changes'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (saved != null) {
      await widget.controller.updateItem(saved);
      if (mounted) setState(() => _item = saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ticketMode) {
      return _buildTicketModeView(context);
    }

    final theme = Theme.of(context);
    final now = DateTime.now();
    final timing = _item.eventTimingLabel(now);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: _item.isPinned ? 'Unpin' : 'Pin',
            onPressed: () async {
              await widget.controller.togglePin(_item);
              if (!mounted) return;
              setState(() => _item = _item.copyWith(isPinned: !_item.isPinned));
            },
            icon: Icon(
              _item.isPinned
                  ? Icons.push_pin_rounded
                  : Icons.push_pin_outlined,
            ),
          ),
          IconButton(
            tooltip: 'Edit details',
            onPressed: _editMetadata,
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Ticket Mode (Max Brightness)',
            onPressed: () => _setTicketMode(true),
            icon: const Icon(Icons.brightness_high_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CategoryBadge(category: _item.category),
                        const SizedBox(width: 8),
                        if (timing != null)
                          Expanded(
                            child: Text(
                              timing,
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: WalletTheme.categoryColor(
                                  _item.category,
                                  theme.brightness,
                                ),
                              ),
                            ),
                          )
                        else
                          const Spacer(),
                        Text(
                          _item.expiryLabel(now),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    if (_item.venueOrDetail != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _item.venueOrDetail!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: () => _setTicketMode(true),
                          icon: const Icon(
                            Icons.brightness_high_rounded,
                            size: 16,
                          ),
                          label: Text(
                            _item.qrPayload != null
                                ? 'Scan QR Mode'
                                : 'Ticket Mode',
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await widget.controller.extendExpiry(_item);
                            final refreshed = widget.controller.allItems
                                .firstWhere(
                                  (e) => e.id == _item.id,
                                  orElse: () => _item,
                                );
                            if (mounted) setState(() => _item = refreshed);
                          },
                          icon: const Icon(Icons.more_time_rounded, size: 16),
                          label: const Text('+7 Days'),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: theme.colorScheme.error,
                          ),
                          onPressed: () async {
                            await widget.controller.tossItem(_item);
                            if (context.mounted) Navigator.pop(context);
                          },
                          icon: const Icon(Icons.delete_outline_rounded, size: 16),
                          label: const Text('Toss'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(child: _buildContentPreview(context)),
        ],
      ),
    );
  }

  Widget _buildContentPreview(BuildContext context) {
    final theme = Theme.of(context);

    switch (_item.type) {
      case WalletItemType.image:
        final file = _item.filePath != null ? File(_item.filePath!) : null;
        if (file == null || !file.existsSync()) {
          return const Center(child: Text('Image file not found offline.'));
        }
        return InteractiveViewer(
          minScale: 0.8,
          maxScale: 5.0,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.file(file),
              ),
            ),
          ),
        );

      case WalletItemType.pdf:
        final file = _item.filePath != null ? File(_item.filePath!) : null;
        if (file == null || !file.existsSync()) {
          return const Center(child: Text('PDF file not found offline.'));
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SfPdfViewer.file(file),
          ),
        );

      case WalletItemType.note:
        final text = _item.textContent ?? '';
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        'Saved Text',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: text));
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Copied to clipboard')),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Copy'),
                      ),
                    ],
                  ),
                  const Divider(),
                  Expanded(
                    child: SingleChildScrollView(
                      child: SelectableText(
                        text,
                        style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
    }
  }

  Widget _buildTicketModeView(BuildContext context) {
    final hasQr = _item.qrPayload != null && _item.qrPayload!.isNotEmpty;
    final showCrispQr = hasQr && !_showOriginalInTicketMode;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => _setTicketMode(false),
        ),
        title: const Text('Ticket Mode · Max Brightness'),
        actions: [
          if (hasQr && _item.type != WalletItemType.note)
            TextButton(
              onPressed: () => setState(
                () => _showOriginalInTicketMode = !_showOriginalInTicketMode,
              ),
              child: Text(
                showCrispQr ? 'Original' : 'Crisp QR',
                style: const TextStyle(color: Colors.tealAccent),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: showCrispQr
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _item.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.black,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (_item.venueOrDetail != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            _item.venueOrDetail!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.black54,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        QrImageView(
                          data: _item.qrPayload!,
                          size: 240,
                          backgroundColor: Colors.white,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          _item.eventTimingLabel(DateTime.now()) ??
                              'Ready to scan',
                          style: const TextStyle(
                            color: Colors.black87,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : _buildContentPreview(context),
      ),
    );
  }
}
