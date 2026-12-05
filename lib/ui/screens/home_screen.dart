import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:temp_wallet/models/wallet_item.dart';
import 'package:temp_wallet/services/share_receiver_service.dart';
import 'package:temp_wallet/state/wallet_controller.dart';
import 'package:temp_wallet/ui/screens/item_detail_screen.dart';
import 'package:temp_wallet/ui/widgets/add_note_sheet.dart';
import 'package:temp_wallet/ui/widgets/wallet_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.shareReceiver,
  });

  final WalletController controller;
  final ShareReceiverService shareReceiver;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final ImagePicker _imagePicker = ImagePicker();
  final TextEditingController _searchController = TextEditingController();
  bool _showSearch = false;
  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initWallet();
    // Refresh countdown badges once per minute while app is open.
    _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  Future<void> _initWallet() async {
    if (!widget.controller.isInitialized) {
      await widget.controller.initialize();
    }
    await widget.shareReceiver.start(
      onFilesReceived: (files) async {
        final count = await widget.controller.importSharedFiles(files);
        if (mounted && count > 0) {
          _showSnack('Saved $count shared item(s) to My Pocket');
        }
      },
    );
    if (mounted && widget.controller.lastPurgedCount > 0) {
      _showSnack(
        'Auto-cleaned ${widget.controller.lastPurgedCount} expired item(s)',
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() => _now = DateTime.now());
      widget.controller.refreshAndPurge();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clockTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _pickScreenshot() async {
    try {
      final picked = await _imagePicker.pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      final item = await widget.controller.importImage(picked.path);
      _showSnack(
        item.eventDateTime != null
            ? 'Added "${item.title}" · Date detected!'
            : 'Saved "${item.title}" for 7 days',
      );
    } catch (e) {
      _showSnack('Could not import image: $e');
    }
  }

  Future<void> _pickPdfOrFile() async {
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg', 'webp'],
      );
      final path = picked?.path;
      if (path == null) return;

      final WalletItem item;
      if (path.toLowerCase().endsWith('.pdf')) {
        item = await widget.controller.importPdf(path);
      } else {
        item = await widget.controller.importImage(path);
      }
      _showSnack(
        item.eventDateTime != null
            ? 'Added "${item.title}" · Date detected!'
            : 'Saved "${item.title}" for 7 days',
      );
    } catch (e) {
      _showSnack('Could not import file: $e');
    }
  }

  Future<void> _openAddNoteSheet({String? initialText}) async {
    final result = await showModalBottomSheet<AddNoteResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AddNoteSheet(initialText: initialText),
    );
    if (result == null) return;

    final item = await widget.controller.importNote(
      text: result.text,
      title: result.title,
      category: result.category,
      eventDateTime: result.eventDateTime,
    );
    _showSnack('Saved "${item.title}"');
  }

  Future<void> _quickPasteClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim();
      if (text == null || text.isEmpty) {
        await _openAddNoteSheet();
        return;
      }
      final item = await widget.controller.importNote(text: text);
      _showSnack('Pasted "${item.title}" into wallet');
    } catch (_) {
      await _openAddNoteSheet();
    }
  }

  Future<void> _tossWithUndo(WalletItem item) async {
    await widget.controller.tossItem(item);
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Tossed "${item.title}"'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => widget.controller.updateItem(item),
        ),
      ),
    );
  }

  void _openDetail(WalletItem item, {bool ticketMode = false}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ItemDetailScreen(
          item: item,
          controller: widget.controller,
          startInTicketMode: ticketMode,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final upNext = ctrl.upNextItems(now: _now);
        final rest = ctrl.remainingItems(now: _now);
        final totalCount = upNext.length + rest.length;

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'My Pocket',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  totalCount == 0
                      ? 'Offline-ready · 7-day auto-expiry'
                      : '$totalCount active · Auto-clears after 7d',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Quick paste clipboard',
                onPressed: _quickPasteClipboard,
                icon: const Icon(Icons.content_paste_go_rounded),
              ),
              IconButton(
                tooltip: _showSearch ? 'Close search' : 'Search wallet',
                onPressed: () {
                  setState(() {
                    _showSearch = !_showSearch;
                    if (!_showSearch) {
                      _searchController.clear();
                      ctrl.setSearchQuery('');
                    }
                  });
                },
                icon: Icon(
                  _showSearch ? Icons.close_rounded : Icons.search_rounded,
                ),
              ),
            ],
          ),
          body: Column(
            children: [
              if (ctrl.isImporting) const LinearProgressIndicator(minHeight: 2),
              if (_showSearch)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: TextField(
                    controller: _searchController,
                    autofocus: true,
                    onChanged: ctrl.setSearchQuery,
                    decoration: InputDecoration(
                      hintText: 'Search movies, PNRs, receipts, notes...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                      isDense: true,
                    ),
                  ),
                ),
              _buildFilterRow(ctrl),
              Expanded(
                child: ctrl.isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : totalCount == 0
                    ? _buildEmptyState(context, ctrl)
                    : RefreshIndicator(
                        onRefresh: () => ctrl.refreshAndPurge(now: DateTime.now()),
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                          children: [
                            if (upNext.isNotEmpty) ...[
                              _SectionHeader(
                                icon: Icons.bolt_rounded,
                                title: 'Up Next',
                                subtitle: 'Auto-surfaced by showtime',
                                accent: theme.colorScheme.primary,
                              ),
                              const SizedBox(height: 8),
                              for (final item in upNext) ...[
                                UpNextHeroCard(
                                  item: item,
                                  now: _now,
                                  onTap: () => _openDetail(item),
                                  onTicketMode: () =>
                                      _openDetail(item, ticketMode: true),
                                  onToss: () => _tossWithUndo(item),
                                ),
                                const SizedBox(height: 10),
                              ],
                              const SizedBox(height: 10),
                            ],
                            if (rest.isNotEmpty) ...[
                              _SectionHeader(
                                icon: Icons.wallet_rounded,
                                title: upNext.isEmpty
                                    ? 'In Your Wallet'
                                    : 'Everything Else',
                                subtitle: 'Swipe left to toss',
                              ),
                              const SizedBox(height: 8),
                              for (final item in rest) ...[
                                WalletItemTile(
                                  item: item,
                                  now: _now,
                                  onTap: () => _openDetail(item),
                                  onToss: () => _tossWithUndo(item),
                                  onTogglePin: () => ctrl.togglePin(item),
                                ),
                                const SizedBox(height: 10),
                              ],
                            ],
                          ],
                        ),
                      ),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                border: Border(
                  top: BorderSide(
                    color: theme.dividerColor.withValues(alpha: 0.15),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: _pickScreenshot,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text(
                        'Photo',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: _pickPdfOrFile,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                      label: const Text(
                        'PDF / File',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _openAddNoteSheet(),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      icon: const Icon(Icons.note_add_outlined, size: 18),
                      label: const Text(
                        'Note',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilterRow(WalletController ctrl) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('All'),
              selected: ctrl.categoryFilter == null,
              onSelected: (_) => ctrl.setCategoryFilter(null),
            ),
          ),
          for (final cat in WalletCategory.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(cat.pluralLabel),
                selected: ctrl.categoryFilter == cat,
                onSelected: (_) => ctrl.setCategoryFilter(
                  ctrl.categoryFilter == cat ? null : cat,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, WalletController ctrl) {
    final theme = Theme.of(context);
    final isFiltered =
        ctrl.searchQuery.isNotEmpty || ctrl.categoryFilter != null;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isFiltered
                    ? Icons.search_off_rounded
                    : Icons.account_balance_wallet_outlined,
                size: 44,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              isFiltered ? 'No matching items' : 'My Pocket is empty',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isFiltered
                  ? 'Try clearing your search or category filter.'
                  : 'Drop in movie tickets, boarding passes, receipts, or copied notes. Everything stays available offline and auto-expires after 7 days.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (!isFiltered) ...[
              const SizedBox(height: 14),
              Text(
                'Tip: Share directly from WhatsApp, Chrome, or your Gallery using the OS Share menu.',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.accent,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = accent ?? theme.colorScheme.onSurface;
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const Spacer(),
        Text(
          subtitle,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
