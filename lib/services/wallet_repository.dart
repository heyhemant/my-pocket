import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:temp_wallet/models/wallet_item.dart';

/// Offline-first persistence layer for [WalletItem] records and cached files.
class WalletRepository {
  WalletRepository({
    sqflite.Database? database,
    this._vaultDirectory,
  }) : _db = database;

  static const _tableName = 'wallet_items';
  static const _dbName = 'temp_wallet.db';
  static bool _ffiInitialized = false;

  sqflite.Database? _db;
  Directory? _vaultDirectory;

  Future<void> init({String? customDbPath, Directory? customVaultDir}) async {
    if (_db != null) return;

    if (customVaultDir != null) {
      _vaultDirectory = customVaultDir;
    } else {
      final docsDir = await getApplicationDocumentsDirectory();
      _vaultDirectory = Directory(p.join(docsDir.path, 'wallet_vault'));
    }
    if (!await _vaultDirectory!.exists()) {
      await _vaultDirectory!.create(recursive: true);
    }

    final dbPath =
        customDbPath ??
        p.join(await _resolveDatabaseDirectory(), _dbName);

    final factory = _databaseFactory();
    _db = await factory.openDatabase(
      dbPath,
      options: sqflite.OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE $_tableName (
              id TEXT PRIMARY KEY,
              title TEXT NOT NULL,
              type TEXT NOT NULL,
              category TEXT NOT NULL,
              file_path TEXT,
              text_content TEXT,
              qr_payload TEXT,
              event_date_time INTEGER,
              venue_or_detail TEXT,
              created_at INTEGER NOT NULL,
              expires_at INTEGER NOT NULL,
              is_pinned INTEGER NOT NULL DEFAULT 0
            )
          ''');
        },
      ),
    );
  }

  Future<String> _resolveDatabaseDirectory() async {
    if (!kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      final docsDir = await getApplicationSupportDirectory();
      if (!await docsDir.exists()) {
        await docsDir.create(recursive: true);
      }
      return docsDir.path;
    }
    return sqflite.getDatabasesPath();
  }

  sqflite.DatabaseFactory _databaseFactory() {
    if (!kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      if (!_ffiInitialized) {
        sqfliteFfiInit();
        _ffiInitialized = true;
      }
      return databaseFactoryFfi;
    }
    return sqflite.databaseFactory;
  }

  sqflite.Database get _database {
    final db = _db;
    if (db == null) {
      throw StateError('WalletRepository must be initialized before use.');
    }
    return db;
  }

  /// Copies an external file into the app's offline vault so it stays accessible
  /// even if the original screenshot or download is deleted.
  Future<String> copyIntoVault(String sourcePath, String itemId) async {
    await init();
    final source = File(sourcePath);
    final ext = p.extension(sourcePath).toLowerCase();
    final destPath = p.join(_vaultDirectory!.path, '$itemId$ext');
    if (source.path == destPath) return destPath;
    final copied = await source.copy(destPath);
    return copied.path;
  }

  Future<List<WalletItem>> getAllItems() async {
    await init();
    final rows = await _database.query(
      _tableName,
      orderBy: 'created_at DESC',
    );
    return rows.map(WalletItem.fromMap).toList();
  }

  Future<void> upsertItem(WalletItem item) async {
    await init();
    await _database.insert(
      _tableName,
      item.toMap(),
      conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteItem(WalletItem item) async {
    await init();
    await _database.delete(
      _tableName,
      where: 'id = ?',
      whereArgs: [item.id],
    );
    await _deleteVaultFile(item.filePath);
  }

  /// Removes all unpinned items whose [expiresAt] is before [now].
  Future<int> purgeExpired({DateTime? now}) async {
    await init();
    final cutoff = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final expiredRows = await _database.query(
      _tableName,
      where: 'is_pinned = 0 AND expires_at < ?',
      whereArgs: [cutoff],
    );

    if (expiredRows.isEmpty) return 0;

    for (final row in expiredRows) {
      await _deleteVaultFile(row['file_path'] as String?);
    }

    return _database.delete(
      _tableName,
      where: 'is_pinned = 0 AND expires_at < ?',
      whereArgs: [cutoff],
    );
  }

  Future<void> _deleteVaultFile(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Ignore file cleanup failures so DB consistency isn't blocked.
    }
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
