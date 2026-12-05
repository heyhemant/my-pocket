import 'package:intl/intl.dart';

/// Kind of payload stored inside a [WalletItem].
enum WalletItemType {
  image,
  pdf,
  note;

  static WalletItemType fromString(String value) {
    return WalletItemType.values.firstWhere(
      (type) => type.name == value,
      orElse: () => WalletItemType.note,
    );
  }
}

/// Semantic category detected from item text or chosen by the user.
enum WalletCategory {
  ticket,
  pass,
  receipt,
  note;

  String get label => switch (this) {
    WalletCategory.ticket => 'Ticket',
    WalletCategory.pass => 'Pass',
    WalletCategory.receipt => 'Receipt',
    WalletCategory.note => 'Note',
  };

  String get pluralLabel => switch (this) {
    WalletCategory.ticket => 'Tickets',
    WalletCategory.pass => 'Passes',
    WalletCategory.receipt => 'Receipts',
    WalletCategory.note => 'Notes',
  };

  static WalletCategory fromString(String value) {
    return WalletCategory.values.firstWhere(
      (cat) => cat.name == value,
      orElse: () => WalletCategory.note,
    );
  }
}

/// Represents a temporary offline-first card, ticket, receipt, or snippet.
class WalletItem {
  const WalletItem({
    required this.id,
    required this.title,
    required this.type,
    required this.category,
    required this.createdAt,
    required this.expiresAt,
    this.filePath,
    this.textContent,
    this.qrPayload,
    this.eventDateTime,
    this.venueOrDetail,
    this.isPinned = false,
  });

  final String id;
  final String title;
  final WalletItemType type;
  final WalletCategory category;
  final String? filePath;
  final String? textContent;
  final String? qrPayload;
  final DateTime? eventDateTime;
  final String? venueOrDetail;
  final DateTime createdAt;
  final DateTime expiresAt;
  final bool isPinned;

  /// True when the item has an event timestamp happening soon or recently started.
  bool isUpNext(DateTime now) {
    if (eventDateTime == null) return false;
    final diff = eventDateTime!.difference(now);
    // Surface events from 3 hours ago up to 36 hours ahead at the top.
    return diff >= const Duration(hours: -3) &&
        diff <= const Duration(hours: 36);
  }

  /// True when an event is currently in progress or about to start within 90m.
  bool isHappeningNow(DateTime now) {
    if (eventDateTime == null) return false;
    final diff = eventDateTime!.difference(now);
    return diff >= const Duration(hours: -2) &&
        diff <= const Duration(minutes: 90);
  }

  bool isExpired(DateTime now) => !isPinned && expiresAt.isBefore(now);

  String? eventTimingLabel(DateTime now) {
    final dt = eventDateTime;
    if (dt == null) return null;

    final diff = dt.difference(now);
    if (diff.inMinutes.abs() <= 20) {
      return 'Happening now';
    }
    if (diff.isNegative && diff >= const Duration(hours: -3)) {
      return 'Started ${diff.inMinutes.abs()}m ago';
    }
    if (!diff.isNegative && diff.inMinutes < 60) {
      return 'In ${diff.inMinutes}m';
    }
    if (!diff.isNegative && diff.inHours < 12) {
      final mins = diff.inMinutes % 60;
      return mins == 0 ? 'In ${diff.inHours}h' : 'In ${diff.inHours}h ${mins}m';
    }

    final today = DateTime(now.year, now.month, now.day);
    final eventDay = DateTime(dt.year, dt.month, dt.day);
    final dayDelta = eventDay.difference(today).inDays;
    final timeText = DateFormat('h:mm a').format(dt);

    if (dayDelta == 0) return 'Today · $timeText';
    if (dayDelta == 1) return 'Tomorrow · $timeText';
    if (dayDelta == -1) return 'Yesterday · $timeText';
    return DateFormat('EEE, d MMM · h:mm a').format(dt);
  }

  String expiryLabel(DateTime now) {
    if (isPinned) return 'Pinned';
    final diff = expiresAt.difference(now);
    if (diff.isNegative) return 'Expiring';
    if (diff.inDays >= 1) return '${diff.inDays}d left';
    if (diff.inHours >= 1) return '${diff.inHours}h left';
    return '${diff.inMinutes.clamp(1, 59)}m left';
  }

  WalletItem copyWith({
    String? id,
    String? title,
    WalletItemType? type,
    WalletCategory? category,
    String? filePath,
    bool clearFilePath = false,
    String? textContent,
    bool clearTextContent = false,
    String? qrPayload,
    bool clearQrPayload = false,
    DateTime? eventDateTime,
    bool clearEventDateTime = false,
    String? venueOrDetail,
    bool clearVenueOrDetail = false,
    DateTime? createdAt,
    DateTime? expiresAt,
    bool? isPinned,
  }) {
    return WalletItem(
      id: id ?? this.id,
      title: title ?? this.title,
      type: type ?? this.type,
      category: category ?? this.category,
      filePath: clearFilePath ? null : (filePath ?? this.filePath),
      textContent: clearTextContent ? null : (textContent ?? this.textContent),
      qrPayload: clearQrPayload ? null : (qrPayload ?? this.qrPayload),
      eventDateTime: clearEventDateTime
          ? null
          : (eventDateTime ?? this.eventDateTime),
      venueOrDetail: clearVenueOrDetail
          ? null
          : (venueOrDetail ?? this.venueOrDetail),
      createdAt: createdAt ?? this.createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
      isPinned: isPinned ?? this.isPinned,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'title': title,
      'type': type.name,
      'category': category.name,
      'file_path': filePath,
      'text_content': textContent,
      'qr_payload': qrPayload,
      'event_date_time': eventDateTime?.millisecondsSinceEpoch,
      'venue_or_detail': venueOrDetail,
      'created_at': createdAt.millisecondsSinceEpoch,
      'expires_at': expiresAt.millisecondsSinceEpoch,
      'is_pinned': isPinned ? 1 : 0,
    };
  }

  factory WalletItem.fromMap(Map<String, Object?> map) {
    final eventMs = map['event_date_time'] as int?;
    return WalletItem(
      id: map['id'] as String,
      title: map['title'] as String,
      type: WalletItemType.fromString(map['type'] as String),
      category: WalletCategory.fromString(map['category'] as String),
      filePath: map['file_path'] as String?,
      textContent: map['text_content'] as String?,
      qrPayload: map['qr_payload'] as String?,
      eventDateTime: eventMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(eventMs),
      venueOrDetail: map['venue_or_detail'] as String?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      expiresAt: DateTime.fromMillisecondsSinceEpoch(map['expires_at'] as int),
      isPinned: (map['is_pinned'] as int? ?? 0) == 1,
    );
  }
}
