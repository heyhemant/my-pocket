import 'package:temp_wallet/models/wallet_item.dart';

/// Structured metadata extracted offline from OCR, PDF text, or clipboard notes.
class ExtractedMetadata {
  const ExtractedMetadata({
    required this.title,
    required this.category,
    required this.expiresAt,
    this.eventDateTime,
    this.venueOrDetail,
  });

  final String title;
  final WalletCategory category;
  final DateTime? eventDateTime;
  final String? venueOrDetail;
  final DateTime expiresAt;
}

/// Offline heuristic parser for tickets, passes, receipts, and quick notes.
class MetadataExtractor {
  MetadataExtractor._();

  static const Duration defaultTtl = Duration(days: 7);

  static const Map<String, int> _monthLookup = {
    'jan': 1,
    'january': 1,
    'feb': 2,
    'february': 2,
    'mar': 3,
    'march': 3,
    'apr': 4,
    'april': 4,
    'may': 5,
    'jun': 6,
    'june': 6,
    'jul': 7,
    'july': 7,
    'aug': 8,
    'august': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'oct': 10,
    'october': 10,
    'nov': 11,
    'november': 11,
    'dec': 12,
    'december': 12,
  };

  static ExtractedMetadata extract({
    required String rawText,
    String? fallbackTitle,
    WalletItemType itemType = WalletItemType.note,
    DateTime? now,
  }) {
    final referenceNow = now ?? DateTime.now();
    final cleanedText = rawText.trim();
    final category = _detectCategory(cleanedText);
    final eventDateTime = _extractEventDateTime(cleanedText, referenceNow);
    final venueOrDetail = _extractDetail(cleanedText, category);
    final title = _extractTitle(
      cleanedText,
      fallbackTitle: fallbackTitle,
      category: category,
      itemType: itemType,
    );
    final expiresAt = computeDefaultExpiry(
      createdAt: referenceNow,
      eventDateTime: eventDateTime,
    );

    return ExtractedMetadata(
      title: title,
      category: category,
      eventDateTime: eventDateTime,
      venueOrDetail: venueOrDetail,
      expiresAt: expiresAt,
    );
  }

  /// Ensures advance bookings don't expire before the event ends, while keeping
  /// everyday receipts/notes to a 7-day window.
  static DateTime computeDefaultExpiry({
    required DateTime createdAt,
    DateTime? eventDateTime,
  }) {
    final sevenDaysOut = createdAt.add(defaultTtl);
    if (eventDateTime == null) return sevenDaysOut;

    final postEvent = eventDateTime.add(const Duration(hours: 24));
    return postEvent.isAfter(sevenDaysOut) ? postEvent : sevenDaysOut;
  }

  static WalletCategory _detectCategory(String text) {
    if (text.isEmpty) return WalletCategory.note;
    final lower = text.toLowerCase();

    final ticketKeywords = [
      'bookmyshow',
      'pvr',
      'inox',
      'cinepolis',
      'imax',
      'showtime',
      'audi',
      'screen',
      'seat',
      'pnr',
      'boarding',
      'flight',
      'train',
      'irctc',
      'ticket',
      'admit',
      'concert',
      'event',
      'booking id',
      'gate',
      'row ',
    ];
    final passKeywords = [
      'boarding pass',
      'visitor pass',
      'entry pass',
      'day pass',
      'metro',
      'qr pass',
      'badge',
      'token no',
    ];
    final receiptKeywords = [
      'invoice',
      'receipt',
      'subtotal',
      'gst',
      'tax',
      'total paid',
      'grand total',
      'amount paid',
      'upi ref',
      'order id',
      'bill no',
      'cashier',
    ];

    int score(List<String> keywords) =>
        keywords.where((k) => lower.contains(k)).length;

    final ticketScore = score(ticketKeywords);
    final passScore = score(passKeywords);
    final receiptScore = score(receiptKeywords);

    if (passScore >= 1 && passScore >= ticketScore && passScore > receiptScore) {
      return WalletCategory.pass;
    }
    if (ticketScore >= 1 && ticketScore >= receiptScore) {
      return WalletCategory.ticket;
    }
    if (receiptScore >= 1) {
      return WalletCategory.receipt;
    }
    return WalletCategory.note;
  }

  static DateTime? _extractEventDateTime(String text, DateTime now) {
    if (text.isEmpty) return null;

    final date = _extractDate(text, now);
    final time = _extractTime(text);

    if (date != null && time != null) {
      return DateTime(date.year, date.month, date.day, time.$1, time.$2);
    }
    if (date != null) {
      // Default to 12:00 PM if only a date is found so it still surfaces cleanly.
      return DateTime(date.year, date.month, date.day, 12, 0);
    }
    if (time != null) {
      // If only a time like "7:30 PM" appears in a ticket/pass snippet, assume today
      // (or tomorrow if that time has already passed by >3 hours).
      var candidate = DateTime(now.year, now.month, now.day, time.$1, time.$2);
      if (candidate.difference(now) < const Duration(hours: -3)) {
        candidate = candidate.add(const Duration(days: 1));
      }
      return candidate;
    }
    return null;
  }

  static DateTime? _extractDate(String text, DateTime now) {
    final lower = text.toLowerCase();

    if (RegExp(r'\btoday\b').hasMatch(lower)) {
      return DateTime(now.year, now.month, now.day);
    }
    if (RegExp(r'\btomorrow\b').hasMatch(lower)) {
      final t = now.add(const Duration(days: 1));
      return DateTime(t.year, t.month, t.day);
    }

    // 1. ISO date: 2026-12-04
    final isoMatch = RegExp(
      r'\b(20\d{2})[-/](0?[1-9]|1[0-2])[-/](0?[1-9]|[12]\d|3[01])\b',
    ).firstMatch(text);
    if (isoMatch != null) {
      return _safeDate(
        int.parse(isoMatch.group(1)!),
        int.parse(isoMatch.group(2)!),
        int.parse(isoMatch.group(3)!),
      );
    }

    // 2. Day Month [Year]: "04 Dec 2026", "4 December", "05 Dec, 26"
    final dmyMonth = RegExp(
      r'\b(0?[1-9]|[12]\d|3[01])(?:st|nd|rd|th)?[\s,/-]+(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)(?:[\s,/-]+(\d{2,4}))?\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (dmyMonth != null) {
      final day = int.parse(dmyMonth.group(1)!);
      final month = _monthLookup[dmyMonth.group(2)!.toLowerCase()]!;
      final yearGroup = dmyMonth.group(3);
      final year = _resolveYear(yearGroup, month, day, now);
      return _safeDate(year, month, day);
    }

    // 3. Month Day [Year]: "Dec 4, 2026", "December 05"
    final mdyMonth = RegExp(
      r'\b(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)[\s,/-]+(0?[1-9]|[12]\d|3[01])(?:st|nd|rd|th)?(?:[\s,/-]+(\d{2,4}))?\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (mdyMonth != null) {
      final month = _monthLookup[mdyMonth.group(1)!.toLowerCase()]!;
      final day = int.parse(mdyMonth.group(2)!);
      final year = _resolveYear(mdyMonth.group(3), month, day, now);
      return _safeDate(year, month, day);
    }

    // 4. Numeric DD/MM/YYYY or DD-MM-YYYY (common in tickets/invoices)
    final slashDate = RegExp(
      r'\b(0?[1-9]|[12]\d|3[01])[-/](0?[1-9]|1[0-2])[-/](20\d{2}|\d{2})\b',
    ).firstMatch(text);
    if (slashDate != null) {
      final first = int.parse(slashDate.group(1)!);
      final second = int.parse(slashDate.group(2)!);
      var year = int.parse(slashDate.group(3)!);
      if (year < 100) year += 2000;
      return _safeDate(year, second, first);
    }

    return null;
  }

  static (int, int)? _extractTime(String text) {
    // 1. 12-hour format with AM/PM: "7:30 PM", "08:15am"
    final amPmMatch = RegExp(
      r'\b(0?[1-9]|1[0-2]):([0-5]\d)\s*(am|pm)\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (amPmMatch != null) {
      var hour = int.parse(amPmMatch.group(1)!);
      final minute = int.parse(amPmMatch.group(2)!);
      final period = amPmMatch.group(3)!.toLowerCase();
      if (period == 'pm' && hour != 12) hour += 12;
      if (period == 'am' && hour == 12) hour = 0;
      return (hour, minute);
    }

    // 2. 24-hour time with explicit time cue to avoid status-bar clocks or ratios.
    final ctx24Match = RegExp(
      r'(?:time|showtime|show|at|dep|departure|boarding|starts|@)\s*[:\-]?\s*\b([01]?\d|2[0-3]):([0-5]\d)\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (ctx24Match != null) {
      return (
        int.parse(ctx24Match.group(1)!),
        int.parse(ctx24Match.group(2)!),
      );
    }

    return null;
  }

  static int _resolveYear(String? yearStr, int month, int day, DateTime now) {
    if (yearStr != null) {
      var y = int.parse(yearStr);
      if (y < 100) y += 2000;
      return y;
    }
    // If the month/day already passed > 30 days ago, assume next year (e.g. Jan ticket bought in Dec).
    final thisYearCandidate = _safeDate(now.year, month, day);
    if (thisYearCandidate != null &&
        thisYearCandidate.isBefore(now.subtract(const Duration(days: 30)))) {
      return now.year + 1;
    }
    return now.year;
  }

  static DateTime? _safeDate(int year, int month, int day) {
    try {
      final dt = DateTime(year, month, day);
      if (dt.year == year && dt.month == month && dt.day == day) {
        return dt;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static String? _extractDetail(String text, WalletCategory category) {
    if (text.isEmpty) return null;

    final detailParts = <String>[];

    final seatMatch = RegExp(
      r'(?:seat(?:s)?|audi(?:torium)?|screen|gate|platform|berth)\s*[:#\-]?\s*([A-Z0-9,\s\-]{1,20})',
      caseSensitive: false,
    ).firstMatch(text);
    if (seatMatch != null) {
      final cleaned = seatMatch.group(0)!.trim().split('\n').first.trim();
      if (cleaned.length <= 28) detailParts.add(cleaned);
    }

    final pnrMatch = RegExp(
      r'(?:pnr|booking\s*id|ref(?:erence)?|order\s*id|ticket\s*#?)\s*[:#\-]?\s*([A-Z0-9\-]{4,18})',
      caseSensitive: false,
    ).firstMatch(text);
    if (pnrMatch != null) {
      detailParts.add(pnrMatch.group(0)!.trim());
    }

    if (category == WalletCategory.receipt || detailParts.isEmpty) {
      final totalMatch = RegExp(
        r'\b(?:grand\s*total|total\s*paid|amount\s*paid|net\s*total|total)\s*[:\-]?\s*((?:₹|INR|Rs\.?|\$|EUR|€)\s?\d[\d,]*(?:\.\d{1,2})?)',
        caseSensitive: false,
      ).firstMatch(text);
      if (totalMatch != null) {
        detailParts.add(totalMatch.group(1)!.trim());
      } else {
        final amountMatch = RegExp(
          r'(?:₹|INR|Rs\.?|\$|EUR|€)\s?\d[\d,]*(?:\.\d{1,2})?',
          caseSensitive: false,
        ).firstMatch(text);
        if (amountMatch != null) {
          detailParts.add(amountMatch.group(0)!.trim());
        }
      }
    }

    if (detailParts.isEmpty) return null;
    return detailParts.take(2).join(' · ');
  }

  static String _extractTitle(
    String text, {
    String? fallbackTitle,
    required WalletCategory category,
    required WalletItemType itemType,
  }) {
    final noisePattern = RegExp(
      r'^(\d{1,2}:\d{2}(\s?[ap]m)?|\d{1,3}%|5g|4g|lte|volte|wi-?fi|m-?ticket|e-?ticket)$',
      caseSensitive: false,
    );

    final lines = text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.length >= 3 && !noisePattern.hasMatch(line))
        .toList();

    for (final line in lines) {
      // Prefer a concise, readable line that isn't a raw URL or long paragraph.
      if (line.length <= 48 && !line.startsWith('http')) {
        return line;
      }
    }

    if (lines.isNotEmpty) {
      final first = lines.first;
      return first.length > 48 ? '${first.substring(0, 45)}...' : first;
    }

    if (fallbackTitle != null && fallbackTitle.trim().isNotEmpty) {
      return _cleanFilename(fallbackTitle.trim());
    }

    return switch ((itemType, category)) {
      (WalletItemType.image, WalletCategory.ticket) => 'Ticket Screenshot',
      (WalletItemType.image, WalletCategory.receipt) => 'Receipt Screenshot',
      (WalletItemType.image, _) => 'Saved Screenshot',
      (WalletItemType.pdf, WalletCategory.ticket) => 'Ticket PDF',
      (WalletItemType.pdf, _) => 'Saved Document',
      (WalletItemType.note, _) => 'Quick Note',
    };
  }

  static String _cleanFilename(String name) {
    final withoutExt = name.replaceFirst(RegExp(r'\.[^.]+$'), '');
    final spaced = withoutExt.replaceAll(RegExp(r'[_-]+'), ' ').trim();
    return spaced.isEmpty ? name : spaced;
  }
}
