// lib/core/chat_notification_listener.dart
//
// App-wide (NOT screen-scoped) listener that shows a system notification
// whenever a message arrives in the user's home group chat — including
// while they're on any OTHER screen of the app.
//
// This is deliberately separate from ChatCubit. ChatCubit only exists (and
// only subscribes to the realtime channel) while CommunityChatScreen is
// mounted — if notifications were driven from ChatCubit instead, they'd
// only ever fire while the chat screen itself is already open, which
// defeats the purpose of a notification.
//
// Call ChatNotificationListener.instance.start() once, right after the
// user is confirmed logged in (successful login), and again on a cold app
// start if a token already exists. See the wiring note at the bottom of
// this file for exactly where — both spots are now wired in.
//
// ⚠️ DEPENDS ON: TokenStorage().readId() returning a value at that point.
// This already needed to be true for ChatCubit's "is this my message"
// check to work — if you saw messages correctly marked as yours/others in
// the chat screen, this will work too. If notifications start firing for
// YOUR OWN messages, that's the tell: readId() is returning null right
// after login, meaning AuthRepository.login()/getMe() isn't persisting the
// id via TokenStorage().saveProfile(id: ...) yet.
//
// ⚠️ SCOPE FLAG: like any WebSocket-driven behaviour, this only runs while
// the app process is alive. See notification_service.dart's header for
// what reliable "even if the app is fully closed" notifications would
// additionally require (FCM/APNs + backend support — not in the current
// API docs).

import 'dart:async';
import '../repositories/chat_repository.dart';
import 'notification_service.dart';
import 'token_storage.dart';
import 'websocket_service.dart';

class ChatNotificationListener {
  ChatNotificationListener._internal();
  static final ChatNotificationListener instance = ChatNotificationListener._internal();

  final ChatRepository _repository = ChatRepository();
  final TokenStorage _tokenStorage = TokenStorage();

  StreamSubscription<PusherEvent>? _eventsSub;
  String? _channelName;
  String? _groupNameCache;
  int? _myId;

  /// CHANGED — this is now set from ONE place: HomeScreen's `_onNavTap`,
  /// based on whether the Chat tab is currently selected in its
  /// IndexedStack. It is deliberately NOT managed from inside
  /// CommunityChatScreen's own initState/dispose anymore — with
  /// IndexedStack, that screen is built once and stays mounted for the
  /// whole session, so its lifecycle methods aren't a reliable "is this
  /// visible right now" signal (that was the root cause of notifications
  /// staying suppressed after navigating away).
  bool isChatScreenActive = false;

  /// Convenience wrapper so call sites can write
  /// `ChatNotificationListener.setChatScreenActive(...)` without going
  /// through `.instance` — writes to the exact same field `_onEvent`
  /// reads below, so there's only ever one source of truth.
  static void setChatScreenActive(bool active) {
    instance.isChatScreenActive = active;
  }

  bool get isRunning => _channelName != null && _eventsSub != null;

  /// Best-effort: reads the logged-in user's id, looks up the home group's
  /// id/name, and starts listening. Safe to call more than once (e.g. once
  /// at app start, once after login) — it's a no-op if already running.
  Future<void> start() async {
    if (isRunning) return;

    _myId = await _tokenStorage.readId();

    await NotificationService.instance.initialize();

    int? groupId;
    String? groupName;
    // 1) Try to get the home group from the chats endpoint first
    try {
      final chats = await _repository.listMyChats();
      for (final c in chats) {
        if (c.context == 'home') {
          groupId = c.groupId;
          groupName = c.groupName;
          break;
        }
      }
    } catch (_) {
      // No active home group yet, or the call failed — nothing to
      // subscribe to right now. Fine to call start() again later (e.g.
      // once the user actually joins a group).
      // ignore and continue to fallback
    }

    // 2) Fallback to the messages endpoint
    if (groupId == null) {
      try {
        final page = await _repository.getHomeMessages(page: 1);
        groupId = page.groupId;
// groupName ??= page.groupName;
      } catch (_) {}
    }

    if (groupId == null) return;

    _groupNameCache = groupName;
    _channelName = 'private-emergency-group.$groupId';
    final sub = WebSocketService.instance.subscribeToPrivateChannel(_channelName!);
    _eventsSub = sub.events.listen(_onEvent);
  }

  void _onEvent(PusherEvent event) {
    // FIXED — same bug as ChatCubit had: the server sends "message.sent"
    // without a leading dot (confirmed from live logs), not
    // ".message.sent". This check would previously never have matched,
    // meaning notifications for messages received while on another screen
    // silently never fired either.
    final name = event.event.startsWith('.') ? event.event.substring(1) : event.event;
    if (name != 'message.sent') return;
    if (isChatScreenActive) return; // already visible in the open chat

    final data = event.data;
    final sender = data['sender'];
    if (sender is! Map) return;

    final senderId = int.tryParse('${sender['id']}');
    if (senderId != null && senderId == _myId) return; // never notify for my own messages

    final senderName = sender['name']?.toString() ?? 'Someone';
    final content = data['content']?.toString() ?? '';
    if (content.isEmpty) return;

    NotificationService.instance.showChatMessageNotification(
      groupName: _groupNameCache ?? 'Community Chat',
      senderName: senderName,
      message: content,
    );
  }

  /// Call on logout — stops listening and forgets the channel, so a
  /// different user logging in on the same device can't get notifications
  /// meant for the previous account.
  void stop() {
    _eventsSub?.cancel();
    _eventsSub = null;
    if (_channelName != null) {
      WebSocketService.instance.unsubscribe(_channelName!);
    }
    _channelName = null;
    _groupNameCache = null;
    _myId = null;
    isChatScreenActive = false;
  }
}

// ─────────────────────────────────────────────────────────────────────────
// WIRING — done in main.dart (cold start, in _hasValidSession) and
// auth_cubit.dart (right after a successful login, in login()). Both just
// call:
//
//      ChatNotificationListener.instance.start();
//
// and logout() calls:
//
//      ChatNotificationListener.instance.stop();
//
// One gap I couldn't cover without seeing sign_up_screen.dart /
// otp_verification_screen.dart: if a FRESHLY REGISTERED user is navigated
// straight to HomeScreen without the app restarting, neither of the two
// spots above runs, so add the same start() call wherever that navigation
// happens (right after verifyRegistrationOtp succeeds) if that's a real
// path in your app.
// ─────────────────────────────────────────────────────────────────────────