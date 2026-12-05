import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:temp_wallet/models/wallet_item.dart';
import 'package:temp_wallet/services/content_processor.dart';
import 'package:temp_wallet/services/wallet_repository.dart';

/// Central state controller for the Temp Wallet app.
class WalletController extends ChangeNotifier {
  WalletController({
    required this._repository,
    required this._processor,
  });

  final WalletRepository _repository;
  final ContentProcessor _processor;

  List<WalletItem> _items = [];
  bool _isInitialized = false;
  bool _isLoading = true;
  bool _isImporting = false;
  String _searchQuery = '';
  WalletCategory? _categoryFilter;
  int _lastPurgedCount = 0;

  bool get isInitialized => _isInitialized;
  bool get isLoading => _isLoading;
  bool get isImporting => _isImporting;
  String get searchQuery => _searchQuery;
  WalletCategory? get categoryFilter => _categoryFilter;
  int get lastPurgedCount => _lastPurgedCount;
  List<WalletItem> get allItems => List.unmodifiable(_items);

  Future<void> initialize({DateTime? now}) async {
    _isLoading = true;
    notifyListeners();

    await _repository.init();
    _lastPurgedCount = await _repository.purgeExpired(now: now);
    _items = await _repository.getAllItems();

    _isInitialized = true;
    _isLoading = false;
    notifyListeners();
  }

  Future<int> refreshAndPurge({DateTime? now}) async {
    final purged = await _repository.purgeExpired(now: now);
    _items = await _repository.getAllItems();
    notifyListeners();
    return purged;
  }

  void setSearchQuery(String query) {
    _searchQuery = query.trim();
    notifyListeners();
  }

  void setCategoryFilter(WalletCategory? category) {
    _categoryFilter = category;
    notifyListeners();
  }

  List<WalletItem> _filteredItems() {
    final q = _searchQuery.toLowerCase();
    return _items.where((item) {
      if (_categoryFilter != null && item.category != _categoryFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return item.title.toLowerCase().contains(q) ||
          (item.venueOrDetail?.toLowerCase().contains(q) ?? false) ||
          (item.textContent?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  /// Time-sensitive items happening soon or in progress, pinned to the top.
  List<WalletItem> upNextItems({DateTime? now}) {
    final referenceNow = now ?? DateTime.now();
    final upNext = _filteredItems()
        .where((item) => item.isUpNext(referenceNow))
        .toList();
    upNext.sort((a, b) => a.eventDateTime!.compareTo(b.eventDateTime!));
    return upNext;
  }

  /// Remaining wallet items sorted by pinned, upcoming date, then newest.
  List<WalletItem> remainingItems({DateTime? now}) {
    final referenceNow = now ?? DateTime.now();
    final upNextIds = upNextItems(now: referenceNow).map((e) => e.id).toSet();
    final rest = _filteredItems()
        .where((item) => !upNextIds.contains(item.id))
        .toList();

    rest.sort((a, b) {
      if (a.isPinned != b.isPinned) {
        return a.isPinned ? -1 : 1;
      }
      final aUpcoming =
          a.eventDateTime != null && a.eventDateTime!.isAfter(referenceNow);
      final bUpcoming =
          b.eventDateTime != null && b.eventDateTime!.isAfter(referenceNow);
      if (aUpcoming != bUpcoming) {
        return aUpcoming ? -1 : 1;
      }
      if (aUpcoming && bUpcoming) {
        return a.eventDateTime!.compareTo(b.eventDateTime!);
      }
      return b.createdAt.compareTo(a.createdAt);
    });
    return rest;
  }

  Future<WalletItem> importImage(String path) async {
    return _runImport(() => _processor.processImageFile(path));
  }

  Future<WalletItem> importPdf(String path) async {
    return _runImport(() => _processor.processPdfFile(path));
  }

  Future<WalletItem> importNote({
    required String text,
    String? title,
    WalletCategory? category,
    DateTime? eventDateTime,
    String? venue,
  }) async {
    return _runImport(
      () => _processor.processTextNote(
        text: text,
        titleOverride: title,
        categoryOverride: category,
        eventDateTimeOverride: eventDateTime,
        venueOverride: venue,
      ),
    );
  }

  Future<int> importSharedFiles(List<SharedMediaFile> files) async {
    var importedCount = 0;
    _isImporting = true;
    notifyListeners();

    try {
      for (final shared in files) {
        if (shared.type == SharedMediaType.text ||
            shared.type == SharedMediaType.url) {
          if (shared.path.trim().isNotEmpty) {
            await _processor.processTextNote(text: shared.path);
            importedCount++;
          }
          continue;
        }

        final file = File(shared.path);
        if (!await file.exists()) continue;

        final ext = p.extension(shared.path).toLowerCase();
        final mime = shared.mimeType?.toLowerCase() ?? '';
        if (mime == 'application/pdf' || ext == '.pdf') {
          await _processor.processPdfFile(shared.path);
          importedCount++;
        } else if (shared.type == SharedMediaType.image ||
            mime.startsWith('image/') ||
            const {'.png', '.jpg', '.jpeg', '.webp', '.heic'}.contains(ext)) {
          await _processor.processImageFile(shared.path);
          importedCount++;
        }
      }
      _items = await _repository.getAllItems();
    } finally {
      _isImporting = false;
      notifyListeners();
    }
    return importedCount;
  }

  Future<void> tossItem(WalletItem item) async {
    await _repository.deleteItem(item);
    _items.removeWhere((e) => e.id == item.id);
    notifyListeners();
  }

  Future<void> togglePin(WalletItem item) async {
    final updated = item.copyWith(isPinned: !item.isPinned);
    await _repository.upsertItem(updated);
    _replaceLocal(updated);
  }

  Future<void> extendExpiry(
    WalletItem item, {
    Duration extension = const Duration(days: 7),
  }) async {
    final base = item.expiresAt.isAfter(DateTime.now())
        ? item.expiresAt
        : DateTime.now();
    final updated = item.copyWith(expiresAt: base.add(extension));
    await _repository.upsertItem(updated);
    _replaceLocal(updated);
  }

  Future<void> updateItem(WalletItem updated) async {
    await _repository.upsertItem(updated);
    _replaceLocal(updated);
  }

  Future<T> _runImport<T>(Future<T> Function() action) async {
    _isImporting = true;
    notifyListeners();
    try {
      final result = await action();
      _items = await _repository.getAllItems();
      return result;
    } finally {
      _isImporting = false;
      notifyListeners();
    }
  }

  void _replaceLocal(WalletItem updated) {
    final index = _items.indexWhere((e) => e.id == updated.id);
    if (index >= 0) {
      _items[index] = updated;
    } else {
      _items.insert(0, updated);
    }
    notifyListeners();
  }
}
