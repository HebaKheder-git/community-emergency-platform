/// Backend notification `type` values, confirmed 2026-08-08.

import '../core/server_time.dart' show parseServerDateTime;
class NotificationType {
  NotificationType._();
  static const sosEmergency = 'sos_emergency';
  static const trustVerificationApproved = 'trust_verification_approved';
  static const trustVerificationRejected = 'trust_verification_rejected';
  static const serviceBookingReceived = 'service_booking_received';
  static const serviceBookingApproved = 'service_booking_approved';
  static const serviceBookingRejected = 'service_booking_rejected';
  static const serviceBookingCompleted = 'service_booking_completed';
  static const serviceRequestApproved = 'service_request_approved';
  static const serviceRequestRejected = 'service_request_rejected';

  /// Excluded from the bell list everywhere in this app — chat already has
  /// its own realtime unread handling (ChatNotificationListener /
  /// SoteriaBottomNav's chatHasUnread).
  static const groupChatMessage = 'group_chat_message';
}

class NotificationNavigation {
  final String? emergencyId;
  final String? webPath;
  final String? appScreen;
  final String? action;

  const NotificationNavigation({
    this.emergencyId,
    this.webPath,
    this.appScreen,
    this.action,
  });

  factory NotificationNavigation.fromJson(Map<String, dynamic> json) {
    return NotificationNavigation(
      emergencyId: json['emergency_id']?.toString(),
      webPath: json['web_path'] as String?,
      appScreen: json['app_screen'] as String?,
      action: json['action'] as String?,
    );
  }
}

class AppNotification {
  final int id;
  final String type;
  final String title;
  final String body;
  final NotificationNavigation? navigation;
  final bool isRead;
  final DateTime? createdAt;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.navigation,
    required this.isRead,
    required this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    // Some payloads send a rich `navigation` object, others only the
    // slimmer `data` object (emergency_id, web_path) — the Postman
    // collection's own test script falls back to `data` when `navigation`
    // is missing, so we mirror that here.
    NotificationNavigation? nav;
    if (json['navigation'] != null) {
      nav = NotificationNavigation.fromJson(
          json['navigation'] as Map<String, dynamic>);
    } else if (json['data'] != null) {
      nav = NotificationNavigation.fromJson(
          json['data'] as Map<String, dynamic>);
    }

    return AppNotification(
      id: (json['id'] as num).toInt(),
      type: json['type'] as String? ?? '',
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      navigation: nav,
      isRead: json['is_read'] as bool? ?? false,
      createdAt: _parseDate(json['created_at'] as String?),
    );
  }

  AppNotification copyWith({bool? isRead}) => AppNotification(
        id: id,
        type: type,
        title: title,
        body: body,
        navigation: navigation,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
      );

  static DateTime? _parseDate(String? raw) {
    if (raw == null) return null;
    // Backend format: "2026-08-07 14:30" — no 'T', no timezone.
    return parseServerDateTime(raw.replaceFirst(' ', 'T'));
  }
}

class NotificationPage {
  final List<AppNotification> items;
  final int currentPage;
  final int lastPage;
  final int total;

  const NotificationPage({
    required this.items,
    required this.currentPage,
    required this.lastPage,
    required this.total,
  });

  bool get hasMore => currentPage < lastPage;

  factory NotificationPage.fromJson(Map<String, dynamic> json) {
    final data = (json['data'] as List<dynamic>? ?? [])
        .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
        .toList();
    final meta = json['meta'] as Map<String, dynamic>? ?? const {};
    return NotificationPage(
      items: data,
      currentPage: (meta['current_page'] as num?)?.toInt() ?? 1,
      lastPage: (meta['last_page'] as num?)?.toInt() ?? 1,
      total: (meta['total'] as num?)?.toInt() ?? data.length,
    );
  }
}