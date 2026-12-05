import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:temp_wallet/models/wallet_item.dart';
import 'package:temp_wallet/services/content_processor.dart';
import 'package:temp_wallet/services/wallet_repository.dart';
import 'package:temp_wallet/state/wallet_controller.dart';

void main() {
  late Directory tempDir;
  late WalletRepository repository;
  late WalletController controller;

  setUp(() async {
    sqfliteFfiInit();
    tempDir = await Directory.systemTemp.createTemp('temp_wallet_test_');
    repository = WalletRepository();
    await repository.init(
      customDbPath: p.join(tempDir.path, 'test.db'),
      customVaultDir: Directory(p.join(tempDir.path, 'vault')),
    );
    controller = WalletController(
      repository: repository,
      processor: ContentProcessor(repository),
    );
  });

  tearDown(() async {
    controller.dispose();
    await repository.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('prioritizes imminent events in Up Next sorted soonest first', () async {
    final now = DateTime(2026, 12, 4, 18, 0);

    final laterTicket = WalletItem(
      id: 't2',
      title: 'Morning Train',
      type: WalletItemType.pdf,
      category: WalletCategory.ticket,
      eventDateTime: DateTime(2026, 12, 5, 8, 30),
      createdAt: now,
      expiresAt: now.add(const Duration(days: 7)),
    );
    final soonTicket = WalletItem(
      id: 't1',
      title: 'Dune Movie Ticket',
      type: WalletItemType.image,
      category: WalletCategory.ticket,
      eventDateTime: DateTime(2026, 12, 4, 19, 30),
      createdAt: now,
      expiresAt: now.add(const Duration(days: 7)),
    );
    final receipt = WalletItem(
      id: 'r1',
      title: 'Cafe Receipt',
      type: WalletItemType.note,
      category: WalletCategory.receipt,
      createdAt: now,
      expiresAt: now.add(const Duration(days: 7)),
    );

    await repository.upsertItem(laterTicket);
    await repository.upsertItem(receipt);
    await repository.upsertItem(soonTicket);

    await controller.initialize(now: now);

    final upNext = controller.upNextItems(now: now);
    final rest = controller.remainingItems(now: now);

    expect(upNext.map((e) => e.id).toList(), ['t1', 't2']);
    expect(rest.map((e) => e.id).toList(), ['r1']);
  });

  test('purges expired unpinned items and vaulted files while keeping pinned', () async {
    final now = DateTime(2026, 12, 4, 18, 0);
    final sourceFile = File(p.join(tempDir.path, 'ticket.txt'));
    await sourceFile.writeAsString('sample ticket file');
    final vaultedPath = await repository.copyIntoVault(sourceFile.path, 'exp1');

    final expiredUnpinned = WalletItem(
      id: 'exp1',
      title: 'Old Receipt',
      type: WalletItemType.image,
      category: WalletCategory.receipt,
      filePath: vaultedPath,
      createdAt: now.subtract(const Duration(days: 8)),
      expiresAt: now.subtract(const Duration(days: 1)),
      isPinned: false,
    );
    final expiredPinned = WalletItem(
      id: 'pin1',
      title: 'Important ID',
      type: WalletItemType.note,
      category: WalletCategory.pass,
      createdAt: now.subtract(const Duration(days: 10)),
      expiresAt: now.subtract(const Duration(days: 3)),
      isPinned: true,
    );

    await repository.upsertItem(expiredUnpinned);
    await repository.upsertItem(expiredPinned);

    await controller.initialize(now: now);

    expect(controller.lastPurgedCount, 1);
    expect(controller.allItems.map((e) => e.id).toList(), ['pin1']);
    expect(await File(vaultedPath).exists(), isFalse);
  });
}
