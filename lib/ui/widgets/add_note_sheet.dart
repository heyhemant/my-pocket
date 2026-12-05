import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:temp_wallet/models/wallet_item.dart';
import 'package:temp_wallet/services/metadata_extractor.dart';

class AddNoteResult {
  const AddNoteResult({
    required this.text,
    this.title,
    this.category,
    this.eventDateTime,
  });

  final String text;
  final String? title;
  final WalletCategory? category;
  final DateTime? eventDateTime;
}

class AddNoteSheet extends StatefulWidget {
  const AddNoteSheet({super.key, this.initialText});

  final String? initialText;

  @override
  State<AddNoteSheet> createState() => _AddNoteSheetState();
}

class _AddNoteSheetState extends State<AddNoteSheet> {
  late final TextEditingController _textController;
  late final TextEditingController _titleController;
  String? _clipboardPreview;
  WalletCategory? _manualCategory;
  DateTime? _manualEventDateTime;
  ExtractedMetadata? _liveMeta;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.initialText ?? '');
    _titleController = TextEditingController();
    _textController.addListener(_recomputePreview);
    _recomputePreview();
    if (widget.initialText == null) {
      _loadClipboard();
    }
  }

  Future<void> _loadClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim();
      if (!mounted) return;
      if (text != null && text.isNotEmpty) {
        setState(() => _clipboardPreview = text);
      }
    } catch (_) {
      // Clipboard may be unavailable in some test/desktop contexts.
    }
  }

  void _recomputePreview() {
    final text = _textController.text.trim();
    if (text.isEmpty) {
      setState(() => _liveMeta = null);
      return;
    }
    setState(() {
      _liveMeta = MetadataExtractor.extract(
        rawText: text,
        itemType: WalletItemType.note,
      );
    });
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final initial = _manualEventDateTime ?? _liveMeta?.eventDateTime ?? now;

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now.subtract(const Duration(days: 7)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (!mounted) return;

    final time = pickedTime ?? TimeOfDay.fromDateTime(initial);
    setState(() {
      _manualEventDateTime = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        time.hour,
        time.minute,
      );
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveCategory = _manualCategory ?? _liveMeta?.category;
    final effectiveEventDt = _manualEventDateTime ?? _liveMeta?.eventDateTime;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Quick Note / Paste',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            if (_clipboardPreview != null &&
                _textController.text.trim().isEmpty) ...[
              const SizedBox(height: 8),
              ActionChip(
                avatar: const Icon(Icons.content_paste_rounded, size: 16),
                label: Text(
                  'Paste from clipboard: ${_clipboardPreview!.replaceAll('\n', ' ')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onPressed: () {
                  _textController.text = _clipboardPreview!;
                },
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _textController,
              maxLines: 4,
              minLines: 3,
              autofocus: widget.initialText == null,
              decoration: InputDecoration(
                hintText:
                    'Paste booking SMS, OTP, gate code, or movie details...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _titleController,
              decoration: InputDecoration(
                labelText: 'Title (optional)',
                hintText: _liveMeta?.title ?? 'Auto-detected from text',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: WalletCategory.values.map((cat) {
                final selected = effectiveCategory == cat;
                return ChoiceChip(
                  label: Text(cat.label),
                  selected: selected,
                  onSelected: (_) => setState(() => _manualCategory = cat),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _pickDateTime,
                  icon: const Icon(Icons.event_rounded, size: 16),
                  label: Text(
                    effectiveEventDt == null
                        ? 'Set event time'
                        : DateFormat('d MMM · h:mm a').format(effectiveEventDt),
                  ),
                ),
                if (effectiveEventDt != null) ...[
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Clear date',
                    onPressed: () => setState(() => _manualEventDateTime = null),
                    icon: const Icon(Icons.clear_rounded, size: 18),
                  ),
                ],
                const Spacer(),
                FilledButton(
                  onPressed: _textController.text.trim().isEmpty
                      ? null
                      : () {
                          Navigator.pop(
                            context,
                            AddNoteResult(
                              text: _textController.text.trim(),
                              title: _titleController.text.trim().isEmpty
                                  ? null
                                  : _titleController.text.trim(),
                              category: _manualCategory,
                              eventDateTime: _manualEventDateTime,
                            ),
                          );
                        },
                  child: const Text('Save to Wallet'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
