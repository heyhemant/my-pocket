import 'dart:io';

import 'package:flutter/material.dart';
import 'package:temp_wallet/models/wallet_item.dart';
import 'package:temp_wallet/ui/theme.dart';

class CategoryBadge extends StatelessWidget {
  const CategoryBadge({super.key, required this.category});

  final WalletCategory category;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final color = WalletTheme.categoryColor(category, brightness);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(WalletTheme.categoryIcon(category), size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            category.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Prominent card shown in the "Up Next" top section for imminent events/tickets.
class UpNextHeroCard extends StatelessWidget {
  const UpNextHeroCard({
    super.key,
    required this.item,
    required this.now,
    required this.onTap,
    required this.onTicketMode,
    required this.onToss,
  });

  final WalletItem item;
  final DateTime now;
  final VoidCallback onTap;
  final VoidCallback onTicketMode;
  final VoidCallback onToss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = WalletTheme.categoryColor(item.category, theme.brightness);
    final isLive = item.isHappeningNow(now);
    final timing = item.eventTimingLabel(now) ?? 'Upcoming';

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: theme.brightness == Brightness.dark ? 0.25 : 0.12),
            theme.cardTheme.color ?? theme.colorScheme.surface,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: accent.withValues(alpha: isLive ? 0.65 : 0.3),
          width: isLive ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isLive ? accent : accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isLive ? Icons.bolt_rounded : Icons.schedule_rounded,
                          size: 14,
                          color: isLive ? Colors.white : accent,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          timing,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isLive ? Colors.white : accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  if (item.qrPayload != null)
                    Icon(
                      Icons.qr_code_2_rounded,
                      size: 18,
                      color: accent,
                    ),
                  const SizedBox(width: 4),
                  IconButton(
                    onPressed: onToss,
                    tooltip: 'Toss now',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.delete_outline_rounded, size: 19),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ItemThumbnail(item: item, size: 58),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (item.venueOrDetail != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            item.venueOrDetail!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  CategoryBadge(category: item.category),
                  const SizedBox(width: 8),
                  Text(
                    item.expiryLabel(now),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: onTicketMode,
                    icon: const Icon(Icons.brightness_high_rounded, size: 16),
                    label: Text(
                      item.qrPayload != null ? 'Show QR' : 'Ticket Mode',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact swipeable card for general wallet items.
class WalletItemTile extends StatelessWidget {
  const WalletItemTile({
    super.key,
    required this.item,
    required this.now,
    required this.onTap,
    required this.onToss,
    required this.onTogglePin,
  });

  final WalletItem item;
  final DateTime now;
  final VoidCallback onTap;
  final VoidCallback onToss;
  final VoidCallback onTogglePin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final timing = item.eventTimingLabel(now);

    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onToss(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: theme.colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Toss',
              style: TextStyle(
                color: theme.colorScheme.onErrorContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.delete_sweep_rounded,
              color: theme.colorScheme.onErrorContainer,
            ),
          ],
        ),
      ),
      child: Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                _ItemThumbnail(item: item, size: 54),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CategoryBadge(category: item.category),
                          const SizedBox(width: 6),
                          if (item.qrPayload != null)
                            Icon(
                              Icons.qr_code_2_rounded,
                              size: 14,
                              color: theme.colorScheme.primary,
                            ),
                          const Spacer(),
                          Text(
                            item.expiryLabel(now),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: item.isPinned
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                              fontWeight: item.isPinned
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        timing ??
                            item.venueOrDetail ??
                            _snippetPreview(item.textContent) ??
                            'Saved offline',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onTogglePin,
                  tooltip: item.isPinned ? 'Unpin' : 'Pin item',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    item.isPinned
                        ? Icons.push_pin_rounded
                        : Icons.push_pin_outlined,
                    size: 18,
                    color: item.isPinned
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String? _snippetPreview(String? text) {
    if (text == null || text.trim().isEmpty) return null;
    return text.replaceAll('\n', ' ').trim();
  }
}

class _ItemThumbnail extends StatelessWidget {
  const _ItemThumbnail({required this.item, required this.size});

  final WalletItem item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = WalletTheme.categoryColor(item.category, theme.brightness);

    if (item.type == WalletItemType.image && item.filePath != null) {
      final file = File(item.filePath!);
      if (file.existsSync()) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.file(
            file,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _iconBox(accent),
          ),
        );
      }
    }
    return _iconBox(accent);
  }

  Widget _iconBox(Color accent) {
    final icon = switch (item.type) {
      WalletItemType.image => Icons.image_rounded,
      WalletItemType.pdf => Icons.picture_as_pdf_rounded,
      WalletItemType.note => WalletTheme.categoryIcon(item.category),
    };

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: accent, size: size * 0.48),
    );
  }
}
