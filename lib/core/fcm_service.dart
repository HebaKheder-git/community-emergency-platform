// lib/core/fcm_service.dart
//
// Firebase Cloud Messaging (push) integration.
//
// UPDATED now that Yosef's FCM doc ("دليل ربط Flutter — إشعارات FCM",
// 2026-07-31) confirms the real endpoints — this now actually registers/
// unregisters the device token, instead of just caching it locally.
//
// Responsibilities:
//  - Ask for notification permission (mainly matters on iOS; Android 13+
//    permission is already requested by NotificationService).
//  - Fetch the FCM token, cache it locally, and register it with the
//    backend (POST /fcm-tokens). Keep it fresh via onTokenRefresh.
//  - Register the top-level background/terminated message handler.
//  - Foreground messages: suppress ONLY group_chat_message (that one's
//    already covered by ChatNotificationListener over the websocket —
//    including its own "am I on the chat screen right now" check). Every
//    other type is shown here, since — per the doc — none of the other 9
//    notification types have a websocket equivalent at all.
//  - Handle "user tapped the notification" — group_chat_message navigation
//    is filled in below; the other 9 types are a TODO because Yosef's doc
//    (sections 8.1–8.9) is still blank for them.
//
// ⚠️ STILL TODO (blocked on the rest of Yosef's doc, not on backend work):
//    - Per-type navigation for the other 9 notification types once
//      sections 8.1–8.9 are filled in
//    - PATCH /api/user-notifications/{id}/read on tap, for the 9 types
//      that carry a notification_id (group_chat_message doesn't) — needs
//      whatever repository notifications_screen.dart already uses, which
//      hasn't been shared yet
//
// NOTE: FcmTokenRepository.registerToken()/unregisterToken() calls are
// wrapped in try/catch here and never rethrow — a failed register/
// unregister should never block login/logout from completing.

import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'notification_service.dart';
import 'token_storage.dart';
import '../repositories/fcm_token_repository.dart';

/// Must stay top-level (or static) and annotated like this — Firebase
/// spins this up in its own background isolate, separate from the running
/// app, whenever a push arrives while the app is backgrounded/terminated.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Own isolate — Firebase.initializeApp() has NOT run here yet.
  await Firebase.initializeApp();
  debugPrint('[FCM][bg] message received: ${message.messageId} data=${message.data}');

  // Nothing else to do: the payload always includes a `notification`
  // block per the doc, so the OS has already (or is about to) display it
  // automatically. Revisit only if a reason to react locally comes up
  // (e.g. updating a locally-cached unread count).
}

class FcmService {
  FcmService._internal();
  static final FcmService instance = FcmService._internal();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final TokenStorage _tokenStorage = TokenStorage();
  final FcmTokenRepository _fcmTokenRepository = FcmTokenRepository();

  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;
  StreamSubscription<String>? _tokenRefreshSub;
  bool _started = false;

  /// Cached in memory so stop() can unregister without an extra storage
  /// read.
  String? currentToken;

  bool get isRunning => _started;

  /// Call once right after login succeeds (and once at cold start if a
  /// valid session already exists, and once for verifyRegistrationOtp() —
  /// see the wiring notes in chat_notification_listener.dart, which this
  /// mirrors). Safe to call more than once; no-ops if already running.
  Future<void> start() async {
    if (_started) return;
    _started = true;

    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    debugPrint('[FCM] permission status: ${settings.authorizationStatus}');

    // iOS: let onMessage handle foreground display instead of also having
    // iOS pop its own banner — avoids double-handling the same message.
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: false,
      badge: true,
      sound: false,
    );

    await _refreshCacheAndRegisterToken();
    _tokenRefreshSub =
        _messaging.onTokenRefresh.listen((_) => _refreshCacheAndRegisterToken());

    _foregroundSub = FirebaseMessaging.onMessage.listen(_onForegroundMessage);
    _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen(_onNotificationTapped);

    // App opened by tapping a notification from a fully-terminated state.
    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) _onNotificationTapped(initialMessage);
  }

  Future<void> _refreshCacheAndRegisterToken() async {
    final token = await _messaging.getToken();
    if (token == null) return;
    currentToken = token;
    await _tokenStorage.saveFcmToken(token);

    try {
      await _fcmTokenRepository.registerToken(token);
      debugPrint('[FCM] token registered with backend: $token');
    } catch (e) {
      // Non-fatal — user still gets push once this succeeds on a later
      // refresh, app resume, or next login. Nothing else in the app
      // depends on this having succeeded synchronously.
      debugPrint('[FCM] token registration failed (will retry on next refresh/start): $e');
    }
  }

  void _onForegroundMessage(RemoteMessage message) {
    final type = message.data['type'];

    if (type == 'group_chat_message') {
      // Already covered by ChatNotificationListener over the websocket,
      // including its own isChatScreenActive check — showing this too
      // would duplicate it.
      debugPrint('[FCM] foreground group_chat_message ignored (handled by websocket listener)');
      return;
    }

    // Every other type (service bookings, SOS, etc.) has no websocket
    // equivalent per the doc, so it needs to be shown here or it's lost
    // for as long as the app stays foregrounded.
    final title = message.notification?.title ?? 'Soteria';
    final body = message.notification?.body ?? '';
    if (body.isEmpty) return;

    debugPrint('[FCM] foreground message type="$type" — showing');
    // CHANGED: now passes `type` through so NotificationService can route
    // this to the right Android channel (emergency_channel vs
    // default_channel) — see notification_service.dart for the mapping.
    // Previously this always used one hardcoded channel/sound for every
    // non-chat type, so SOS alerts sounded identical to routine bookings.
    NotificationService.instance.showGenericNotification(title: title, body: body, type: type);

    // TODO: once notification_id-based read tracking exists, mark this
    // as delivered/seen here too, not just on tap — check with Yosef
    // whether that's expected or if "read" only means "tapped".
  }

  void _onNotificationTapped(RemoteMessage message) {
    final data = message.data;
    switch (data['type']) {
      case 'group_chat_message':
        // TODO: wire to your navigator/router, e.g.
        // navigatorKey.currentState?.pushNamed(
        //   '/chat', arguments: {'groupId': data['group_id']},
        // );
        debugPrint('[FCM] tapped group_chat_message -> group ${data['group_id']}');
        break;
      default:
        // TODO: the other 9 types (sections 8.1–8.9 in Yosef's doc are
        // still blank) — once their data.type values and target screens
        // are documented, add a case per type here, plus a call to
        // PATCH /api/user-notifications/{id}/read using data['notification_id'].
        debugPrint('[FCM] tapped notification of undocumented type="${data['type']}" data=$data');
    }
  }

  /// Call on logout — MUST run while the auth token is still valid, since
  /// DELETE /fcm-tokens requires auth. See the reordered AuthCubit.logout().
  Future<void> stop() async {
    await _foregroundSub?.cancel();
    await _openedAppSub?.cancel();
    await _tokenRefreshSub?.cancel();
    _foregroundSub = null;
    _openedAppSub = null;
    _tokenRefreshSub = null;

    final token = currentToken;
    if (token != null) {
      try {
        await _fcmTokenRepository.unregisterToken(token);
        debugPrint('[FCM] token unregistered with backend');
      } catch (e) {
        // Non-fatal — logout must still complete. A 404 (already gone)
        // is expected and fine per the doc; anything else just means a
        // stray token sits server-side until it's overwritten or FCM
        // reports it dead (see the doc's section 11 on dead-token cleanup).
        debugPrint('[FCM] token unregister failed (continuing logout anyway): $e');
      }
    }

    await _tokenStorage.clearFcmToken();
    currentToken = null;
    _started = false;
  }
}