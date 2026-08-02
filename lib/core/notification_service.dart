// lib/core/notification_service.dart
//
// Wraps flutter_local_notifications to show a transient system notification
// whenever a new home-group chat message arrives. "Transient" here means:
// no in-app notification history/list is kept by this app (nothing is
// written to any backend or local DB) — this only shows the normal OS
// notification banner, same as any other flutter_local_notifications call.
// That's a separate thing from the OS's own notification shade, which
// isn't something an app can opt out of and still be useful.
//
// ⚠️ SCOPE FLAG: this only fires while the Flutter app process is alive —
// reliably in the foreground, best-effort in the background depending on
// the OS/manufacturer's battery-saving behaviour, and NOT AT ALL once the
// app is fully terminated/swiped away. Notifications that must arrive even
// when the app is killed need real push notifications (FCM/APNs) sent from
// the backend when a message is created — see the note at the bottom of
// chat_notification_listener.dart for what that would additionally need.

import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/foundation.dart' show debugPrint;

class NotificationService {
  NotificationService._internal();
  static final NotificationService instance = NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const String _channelId = 'chat_messages';
  static const String _channelName = 'Group chat messages';
  static const String _channelDescription = 'New messages in your home emergency group chat';

  /// Android: filename WITHOUT extension. Must already exist at
  /// android/app/src/main/res/raw/message_notification_sound.mp3
  /// (Android resource names must be lowercase letters/digits/underscores
  /// only — that's why it can't be the original "messageNotificationSound.mp3" name).
  static const String _androidSoundResourceName = 'message_notification_sound';

  /// iOS/macOS: filename WITH extension. Must be added to the Xcode
  /// project's "Copy Bundle Resources" build phase. See the setup notes
  /// in the chat reply for why .wav/.caf is recommended over .mp3 here.
  static const String _darwinSoundFileName = 'messageNotificationSound.wav';

  Future<void> initialize() async {
    if (_initialized) return;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
      // Show the banner + play the sound even while the app is in the
      // foreground — that's the whole point of a chat notification.
      defaultPresentAlert: true,
      defaultPresentSound: true,
      defaultPresentBadge: true,
    );

    await _plugin.initialize(
      settings: const InitializationSettings(android: androidInit, iOS: darwinInit),
    );

    if (Platform.isAndroid) {
      final androidImpl = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

      // Required on Android 13+ (API 33+) — without this the channel is
      // created but nothing is ever actually shown.
      await androidImpl?.requestNotificationsPermission();

      // NOTE: a channel's sound is locked in the first time that channel
      // is created on a given device. If you're iterating on the sound
      // file during development and it's not updating, uninstall the app
      // (or bump _channelId) to see the change take effect.
      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDescription,
          importance: Importance.high,
          playSound: true,
          sound: RawResourceAndroidNotificationSound(_androidSoundResourceName),
        ),
      );
    }

    _initialized = true;
  }

  /// Shows a transient notification for any non-chat push (service
/// bookings, SOS responses, etc — the other 9 of the 10 backend
/// notification types per Yosef's FCM doc). Reuses the chat channel for
/// now since there's only one set up; split into a second channel later
/// if these need different importance/sound.
Future<void> showGenericNotification({
  required String title,
  required String body,
}) async {
  if (!_initialized) await initialize();
  if (Platform.isAndroid) {
    final androidImpl =
        _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (await androidImpl?.areNotificationsEnabled() != true) return;
  }

  final details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      sound: const RawResourceAndroidNotificationSound(_androidSoundResourceName),
      styleInformation: BigTextStyleInformation(_truncate(body, 200)),
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      sound: _darwinSoundFileName,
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
  /// persisted by this app — purely an OS notification banner.
  Future<void> showChatMessageNotification({
    required String groupName,
    required String senderName,
    required String message,
  }) async {
    if (!_initialized) {
      await initialize();
    }
    // التحقق من صلاحية الإشعارات في أندرويد (اختياري لكنه مفيد)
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
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        sound: const RawResourceAndroidNotificationSound(_androidSoundResourceName),
        styleInformation: BigTextStyleInformation(_truncate(message, 200)),
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        sound: _darwinSoundFileName,
      ),
    );

    // A fresh id per call (instead of one fixed id) lets several stack in
    // the shade like any normal chat app, rather than each new message
    // overwriting the last one.
    final id = DateTime.now().millisecondsSinceEpoch.remainder(1 << 31);

    try{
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