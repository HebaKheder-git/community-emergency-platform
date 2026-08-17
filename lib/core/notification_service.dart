// lib/core/notification_service.dart
//
// Wraps flutter_local_notifications to show transient system notifications.
//
// UPDATED (Android sound-routing fix per Yosef's "دليل تكامل أصوات
// الإشعارات — Android FCM Notification Channels", 2026-08-16):
//   Backend now sends android.notification.channel_id on every FCM push,
//   resolved from data.type. This file's job is the other half of that
//   contract: register the 3 channel IDs he specified — with the SAME
//   spelling — and attach the right sound to each one.
//
//   channel_id must be byte-for-byte identical to Backend's, or Android
//   can't find the channel and silently falls back to a generic one:
//     sos_emergency        -> emergency_channel  (emergency_sound)
//     group_chat_message   -> chat_channel       (chat_sound)
//     anything else (8 other types) -> default_channel (system default sound)
//
// ⚠️ SCOPE: Android only, per explicit request — iOS sound differentiation
// is intentionally NOT implemented here. The existing single Darwin sound
// file/behavior is left exactly as it was; revisit only if iOS support is
// ever prioritized.
//
// ⚠️ A channel's sound is locked in the first time that channel ID is
// created on a given device. If you swap emergency_sound.mp3 /
// chat_sound.mp3 for a different file later, the OLD sound keeps playing
// on devices that already created the channel — you'd need to bump the
// channel id (e.g. 'emergency_channel_v2') AND get Backend to send the new
// id, or have the user uninstall/reinstall. Fine for now since these are
// the first sounds ever set.
//
// ⚠️ SCOPE FLAG (unchanged from before): local notifications shown via
// this service only fire while the Flutter process is alive. Pushes that
// must arrive while the app is fully killed rely on Android displaying the
// FCM `notification` block itself, using whichever channel_id Backend
// sent — which is exactly why the channels below must already be
// registered (see initialize() call site in main.dart) before any push
// can arrive, not just before the user opens a screen that shows one.

import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/foundation.dart' show debugPrint;

class NotificationService {
  NotificationService._internal();
  static final NotificationService instance = NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  // Channel IDs — MUST match Backend's FirebaseService::resolveAndroidChannelId()
  // exactly (section 4.2 of Yosef's doc). Do not rename without confirming
  // with him first — a mismatch means Android can't find the channel and
  // falls back to a generic default, silently.
  static const String _emergencyChannelId = 'emergency_channel';
  static const String _chatChannelId = 'chat_channel';
  static const String _defaultChannelId = 'default_channel';

  static const String _emergencyChannelName = 'تنبيهات الطوارئ';
  static const String _chatChannelName = 'رسائل المحادثة';
  static const String _defaultChannelName = 'إشعارات عامة';

  static const String _emergencyChannelDescription = 'إشعارات SOS وطلبات الاستجابة';
  static const String _chatChannelDescription = 'إشعارات شات الغروب';
  static const String _defaultChannelDescription = 'خدمات، حجوزات، توثيق';

  /// Android: filenames WITHOUT extension. Must exist at
  /// android/app/src/main/res/raw/emergency_sound.mp3 and
  /// android/app/src/main/res/raw/chat_sound.mp3 respectively.
  /// (Android resource names: lowercase letters/digits/underscores only.)
  static const String _emergencySoundResourceName = 'emergency_sound';
  static const String _chatSoundResourceName = 'chat_sound';
  // default_channel intentionally has NO custom sound resource — falls
  // back to the OS's system default notification sound. Only 2 audio
  // files were provided (emergency + chat), which matches the original
  // requirement: "for any other type, use the default notification sound".

  Future<void> initialize() async {
    if (_initialized) return;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(
      settings: const InitializationSettings(android: androidInit),
    );

    if (Platform.isAndroid) {
      final androidImpl = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

      // Required on Android 13+ (API 33+) — without this, channels are
      // created but nothing is ever actually shown.
      await androidImpl?.requestNotificationsPermission();

      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          _emergencyChannelId,
          _emergencyChannelName,
          description: _emergencyChannelDescription,
          importance: Importance.max,
          playSound: true,
          sound: RawResourceAndroidNotificationSound(_emergencySoundResourceName),
        ),
      );

      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          _chatChannelId,
          _chatChannelName,
          description: _chatChannelDescription,
          importance: Importance.high,
          playSound: true,
          sound: RawResourceAndroidNotificationSound(_chatSoundResourceName),
        ),
      );

      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          _defaultChannelId,
          _defaultChannelName,
          description: _defaultChannelDescription,
          importance: Importance.defaultImportance,
          playSound: true,
          // No `sound:` override here on purpose -> system default sound.
        ),
      );
    }

    _initialized = true;
  }

  /// Maps a backend `data.type` value to the Android channel it belongs to.
  /// MUST mirror Backend's FirebaseService::resolveAndroidChannelId() —
  /// see sections 4.2 / 5.2 of Yosef's FCM sounds doc. Exposed as public
  /// static so other files (e.g. FcmService) can reuse the same mapping
  /// instead of re-implementing it.
  static String channelIdForType(String? type) {
    switch (type) {
      case 'sos_emergency':
        return _emergencyChannelId;
      case 'group_chat_message':
        return _chatChannelId;
      default:
        return _defaultChannelId;
    }
  }

  static String _channelNameFor(String channelId) {
    switch (channelId) {
      case _emergencyChannelId:
        return _emergencyChannelName;
      case _chatChannelId:
        return _chatChannelName;
      default:
        return _defaultChannelName;
    }
  }

  static String _channelDescriptionFor(String channelId) {
    switch (channelId) {
      case _emergencyChannelId:
        return _emergencyChannelDescription;
      case _chatChannelId:
        return _chatChannelDescription;
      default:
        return _defaultChannelDescription;
    }
  }

  /// Shows a transient notification for any non-chat push (service
  /// bookings, SOS, etc — 9 of the 10 backend notification types; chat is
  /// suppressed by the caller since it's handled over the websocket
  /// instead — see FcmService._onForegroundMessage).
  ///
  /// [type] should be the raw `data['type']` value from the FCM message —
  /// used to pick the correct channel (and therefore sound). Falls back to
  /// default_channel for null/unrecognized types.
  Future<void> showGenericNotification({
    required String title,
    required String body,
    String? type,
  }) async {
    if (!_initialized) await initialize();
    if (Platform.isAndroid) {
      final androidImpl =
          _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (await androidImpl?.areNotificationsEnabled() != true) return;
    }

    final channelId = channelIdForType(type);
    final channelName = _channelNameFor(channelId);
    final channelDescription = _channelDescriptionFor(channelId);

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: channelId == _emergencyChannelId ? Importance.max : Importance.high,
        priority: channelId == _emergencyChannelId ? Priority.max : Priority.high,
        playSound: true,
        styleInformation: BigTextStyleInformation(_truncate(body, 200)),
        // No explicit `sound:` here — Android plays whichever sound was
        // registered on this channel_id back in initialize(). A per-call
        // sound override is ignored once the channel already exists.
      ),
    );

    final id = DateTime.now().millisecondsSinceEpoch.remainder(1 << 31);
    try {
      await _plugin.show(id: id, title: title, body: _truncate(body, 120), notificationDetails: details);
    } catch (e) {
      debugPrint('[Notif] Error showing generic notification: $e');
    }
  }

  /// Shows one transient notification for a new chat message. Nothing is
  /// persisted by this app — purely an OS notification banner. Always
  /// routed to chat_channel (chat_sound), regardless of caller.
  Future<void> showChatMessageNotification({
    required String groupName,
    required String senderName,
    required String message,
  }) async {
    if (!_initialized) {
      await initialize();
    }
    if (Platform.isAndroid) {
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

      final enabled = await androidImpl?.areNotificationsEnabled();

      if (enabled != true) {
        debugPrint('[Notif] Notifications disabled');
        return;
      }
    }

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _chatChannelId,
        _chatChannelName,
        channelDescription: _chatChannelDescription,
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        styleInformation: BigTextStyleInformation(_truncate(message, 200)),
      ),
    );

    // A fresh id per call (instead of one fixed id) lets several stack in
    // the shade like any normal chat app, rather than each new message
    // overwriting the last one.
    final id = DateTime.now().millisecondsSinceEpoch.remainder(1 << 31);

    try {
      await _plugin.show(
        id: id,
        title: '$groupName • Soteria',
        body: '$senderName: ${_truncate(message, 120)}',
        notificationDetails: details,
      );
    } catch (e) {
      debugPrint('[Notif] Error showing notification: $e');
    }
  }

  static String _truncate(String text, int maxLength) {
    final oneLine = text.replaceAll('\n', ' ').trim();
    if (oneLine.length <= maxLength) return oneLine;
    return '${oneLine.substring(0, maxLength)}…';
  }
}