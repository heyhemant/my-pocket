import 'package:flutter_test/flutter_test.dart';
import 'package:temp_wallet/models/wallet_item.dart';
import 'package:temp_wallet/services/metadata_extractor.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 4, 15, 0);

  group('MetadataExtractor', () {
    test('extracts movie ticket category, showtime, seat, and clean title', () {
      const ocrText = '''
9:41
5G
100%
Interstellar IMAX
PVR ICON: Phoenix Palladium
04 Dec 2026 | Showtime: 7:30 PM
Audi 2 - Seat: F12, F13
Booking ID: BMS849201
''';

      final meta = MetadataExtractor.extract(
        rawText: ocrText,
        itemType: WalletItemType.image,
        now: fixedNow,
      );

      expect(meta.category, WalletCategory.ticket);
      expect(meta.title, 'Interstellar IMAX');
      expect(meta.eventDateTime, DateTime(2026, 12, 4, 19, 30));
      expect(meta.venueOrDetail, contains('Audi 2'));
      expect(meta.expiresAt, fixedNow.add(const Duration(days: 7)));
    });

    test('extends expiry beyond 7 days for advance future bookings', () {
      const text = '''
Flight Boarding Pass
IndiGo 6E-204
20 Dec 2026 · 08:15 AM
Gate: A4
''';

      final meta = MetadataExtractor.extract(
        rawText: text,
        itemType: WalletItemType.pdf,
        now: fixedNow,
      );

      expect(meta.eventDateTime, DateTime(2026, 12, 20, 8, 15));
      expect(
        meta.expiresAt,
        DateTime(2026, 12, 20, 8, 15).add(const Duration(hours: 24)),
      );
    });

    test('detects receipt category and amount', () {
      const receipt = '''
Blue Tokai Coffee Roasters
Invoice #4412
Subtotal ₹400
GST ₹20
Total Paid: ₹420
''';

      final meta = MetadataExtractor.extract(
        rawText: receipt,
        itemType: WalletItemType.image,
        now: fixedNow,
      );

      expect(meta.category, WalletCategory.receipt);
      expect(meta.title, 'Blue Tokai Coffee Roasters');
      expect(meta.venueOrDetail, contains('420'));
      expect(meta.eventDateTime, isNull);
    });

    test('parses relative dates and numeric DD/MM/YYYY formats', () {
      final tomorrowMeta = MetadataExtractor.extract(
        rawText: 'Doctor appointment Tomorrow at 10:45 AM',
        now: fixedNow,
      );
      expect(tomorrowMeta.eventDateTime, DateTime(2026, 12, 5, 10, 45));

      final slashMeta = MetadataExtractor.extract(
        rawText: 'Concert Entry Pass 06/12/2026 08:00 PM',
        now: fixedNow,
      );
      expect(slashMeta.eventDateTime, DateTime(2026, 12, 6, 20, 0));
    });
  });
}
