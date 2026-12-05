import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:temp_wallet/main.dart';
import 'package:temp_wallet/models/wallet_item.dart';
import 'package:temp_wallet/services/content_processor.dart';
import 'package:temp_wallet/services/share_receiver_service.dart';
import 'package:temp_wallet/services/wallet_repository.dart';
import 'package:temp_wallet/state/wallet_controller.dart';

void main() {
  testWidgets('HomeScreen displays Up Next ticket section and wallet items', (
    tester,
  ) async {
    sqfliteFfiInit();
    late Directory tempDir;
    late WalletRepository repo;
    late WalletController controller;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('temp_wallet_ui_');
      repo = WalletRepository();
      await repo.init(
        customDbPath: p.join(tempDir.path, 'ui.db'),
        customVaultDir: Directory(p.join(tempDir.path, 'vault')),
      );

      final now = DateTime.now();
      await repo.upsertItem(
        WalletItem(
          id: 'movie-1',
          title: 'Pushpa 2 IMAX',
          type: WalletItemType.note,
          category: WalletCategory.ticket,
          venueOrDetail: 'Audi 1 · Seat G14',
          eventDateTime: now.add(const Duration(minutes: 45)),
          createdAt: now,
          expiresAt: now.add(const Duration(days: 7)),
        ),
      );
      await repo.upsertItem(
        WalletItem(
          id: 'note-1',
          title: 'Parcel OTP 4829',
          type: WalletItemType.note,
          category: WalletCategory.note,
          textContent: 'Delivery OTP is 4829',
          createdAt: now,
          expiresAt: now.add(const Duration(days: 7)),
        ),
      );

      controller = WalletController(
        repository: repo,
        processor: ContentProcessor(repo),
      );
      await controller.initialize(now: now);
    });

    addTearDown(() async {
      controller.dispose();
      await repo.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    await tester.pumpWidget(
      TempWalletApp(
        controller: controller,
        shareReceiver: ShareReceiverService(),
      ),
    );
    await tester.pump();

    expect(find.text('Temp Wallet'), findsOneWidget);
    expect(find.text('Up Next'), findsOneWidget);
    expect(find.text('Pushpa 2 IMAX'), findsOneWidget);
    expect(find.text('Everything Else'), findsOneWidget);
    expect(find.text('Parcel OTP 4829'), findsOneWidget);
  });
}
