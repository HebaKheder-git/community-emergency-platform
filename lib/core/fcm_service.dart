// lib/core/fcm_service.dart
//
// Firebase Cloud Messaging (push) integration — CLIENT SIDE ONLY for now.
//
// This intentionally does NOT send the FCM token anywhere yet: Yosef has
// not built a "register device token" endpoint. The token is fetched and
// cached locally via TokenStorage so that the moment that endpoint exists,
// wiring it up is a one-line change (see the TODOs below) instead of a new
// feature.
//
// Responsibilities:
//  - Ask for notification permission (mainly matters on iOS; Android 13+
//    permission is already requested by NotificationService).
//  - Fetch + cache the FCM registration token, and keep it fresh via
//    onTokenRefresh.
//  - Register the top-level background/terminated message handler.
//  - Suppress FCM's own foreground notification display for chat messages,
//    because ChatNotificationListener (websocket-driven) already shows a
//    local notification while the app process is alive — showing both
//    would duplicate. See that file's header for exactly which states it
//    covers vs. what FCM adds (fully backgrounded / terminated).
//  - Handle "user tapped the notification" (both cold-start and
//    warm-background taps) — navigation is left as a TODO since it
//    depends on how routing is wired in main.dart.
//
// ⚠️ NOT INCLUDED YET (blocked on backend):
//    - POST-ing the token to the backend on start()
//    - Un-registering the token on logout (stop())
//    - Deciding the message payload shape with Yosef (see NOTE below)
//
// NOTE for Yosef: recommend sending FCM messages with a `notification`
// block (title/body), not data-only. That way Android/iOS auto-display the
// system notification whenever the app is backgrounded or terminated, with
// zero extra client code — the background handler below only needs to run
// for token bookkeeping / (future) analytics, not to manually build a
// notification. If a data-only payload is preferred instead (e.g. to fully
// control formatting), flag it — the background handler would then need
// flutter_local_notifications initialized inside the background isolate,
// which is a bigger change than what's here now.

import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'token_storage.dart';

/// Must stay top-level (or static) and annotated like this — Firebase
/// spins this up in its own background isolate, separate from the running
/// app, whenever a push arrives while the app is backgrounded/terminated.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Own isolate — Firebase.initializeApp() has NOT run here yet, so
  // anything Firebase-dependent needs its own initialize call first.
  await Firebase.initializeApp();
  debugPrint('[FCM][bg] message received: ${message.messageId} data=${message.data}');

  // Nothing else to do right now: if the payload includes a `notification`
  // block, the OS has already (or is about to) display it automatically.
  // Once there's a reason to react to background pushes locally (e.g.
  // updating a locally-cached unread count), do it here.
}

class FcmService {
  FcmService._internal();
  static final FcmService instance = FcmService._internal();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final TokenStorage _tokenStorage = TokenStorage();

  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;
  StreamSubscription<String>? _tokenRefreshSub;
  bool _started = false;

  /// Cached in memory too, so callers (e.g. a future DeviceRepository)
  /// don't need to `await` secure storage just to read it back.
  String? currentToken;

  bool get isRunning => _started;

  /// Call once right after login succeeds, and once at cold start if a
  /// valid session already exists — same two spots documented at the
  /// bottom of chat_notification_listener.dart. Safe to call more than
  /// once; no-ops if already running.
  Future<void> start() async {
    if (_started) return;
    _started = true;

    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    debugPrint('[FCM] permission status: ${settings.authorizationStatus}');

    // iOS: while the app is in the foreground, let onMessage handle it
    // instead of also having iOS pop its own banner — avoids the same
    // duplicate-notification problem as the foreground case below.
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: false,
      badge: true,
      sound: false,
    );

    await _refreshAndCacheToken();
    _tokenRefreshSub = _messaging.onTokenRefresh.listen((_) => _refreshAndCacheToken());

    _foregroundSub = FirebaseMessaging.onMessage.listen(_onForegroundMessage);
    _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen(_onNotificationTapped);

    // App opened by tapping a notification from a fully-terminated state.
    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) _onNotificationTapped(initialMessage);
  }

  Future<void> _refreshAndCacheToken() async {
    final token = await _messaging.getToken();
    if (token == null) return;
    currentToken = token;
    await _tokenStorage.saveFcmToken(token);
    debugPrint('[FCM] token cached locally: $token');

    // TODO once Yosef ships a "register device token" endpoint:
    // await DeviceRepository().registerToken(token);
  }

  void _onForegroundMessage(RemoteMessage message) {
    // Deliberately NOT showing a notification here. While the app process
    // is alive (foreground OR background-but-alive), ChatNotificationListener
    // already covers new chat messages via the websocket. Showing one here
    // too would duplicate it. Revisit this if/when a push type is added
    // that ISN'T also delivered over the websocket (e.g. a broadcast to
    // users who aren't currently in the chat's channel at all).
    debugPrint('[FCM] foreground message (not shown, handled by websocket listener): ${message.data}');
  }

  void _onNotificationTapped(RemoteMessage message) {
    // TODO: hook this up to whatever navigation/routing main.dart uses,
    // e.g. navigatorKey.currentState?.pushNamed('/chat'). Left unwired for
    // now — send over main.dart's routing setup if you'd like this filled in.
    debugPrint('[FCM] notification tapped, data=${message.data}');
  }

  /// Call on logout, mirroring ChatNotificationListener.stop().
  Future<void> stop() async {
    await _foregroundSub?.cancel();
    await _openedAppSub?.cancel();
    await _tokenRefreshSub?.cancel();
    _foregroundSub = null;
    _openedAppSub = null;
    _tokenRefreshSub = null;
    _started = false;

    // Deliberately NOT clearing the cached token or calling
    // _messaging.deleteToken() yet. Once the backend can unregister a
    // token, logout should do, in this order:
    //   1. await DeviceRepository().unregisterToken(currentToken)
    //   2. await _tokenStorage.clearFcmToken()
    //   3. await _messaging.deleteToken()
    // so a logged-out device stops receiving push before we forget which
    // token it had.
  }
}