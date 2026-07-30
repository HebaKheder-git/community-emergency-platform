// lib/core/websocket_service.dart
//
// Standalone Pusher/Reverb-protocol WebSocket client.
//
// Reverb speaks the Pusher "protocol 7" wire format. This talks that
// protocol directly over `web_socket_channel` instead of depending on a
// third-party Pusher SDK, so:
//   • we control exactly how private-channel auth is signed (Bearer token
//     header on our own POST to /broadcasting/auth, not just a bare
//     authEndpoint URL)
//   • the SAME connection can host multiple private channels at once —
//     chat today, SOS alerts later — without opening a second socket
//   • reconnect / heartbeat / fallback-polling behaviour lives in one
//     place instead of being re-implemented per feature
//
// ⚠️ ASSUMPTION FLAG (please confirm once you can hit the real server):
//   The "أحداث WebSocket" doc says channel auth is POST /api/broadcasting/auth
//   — i.e. ApiConfig.baseUrl + '/broadcasting/auth' — which is what
//   WsConfig.broadcastAuthUrl below points at. This differs from the
//   Postman collection, which called it against a separate `server_url`
//   with NO `/api` prefix. If subscribing 404s, try dropping '/api'.
//
//   THIS IS THE #1 SUSPECT for "I don't receive the other person's live
//   messages" — check the [WS] logs below for exactly what happens when
//   subscribing.
//
// DEBUG LOGGING: every step now logs with a "[WS]" prefix so you can watch
// the console while testing. These are plain debugPrint calls, not gated
// behind kDebugMode — trim them (or wrap in `if (kDebugMode)`) once the
// realtime issue is confirmed fixed.
//
// Usage (see ChatCubit for a full example):
//   final sub = WebSocketService.instance
//       .subscribeToPrivateChannel('private-emergency-group.$groupId');
//   sub.events.listen((e) { switch (e.event) { ... } });
//   ...
//   WebSocketService.instance.unsubscribe('private-emergency-group.$groupId');

import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
//import 'package:flutter/foundation.dart' show debugPrint;
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/status.dart' as ws_status;
import 'token_storage.dart';

/// ── Config ───────────────────────────────────────────────────────────────
/// Everything Reverb-specific lives here so it's a one-line change if the
/// host/key ever changes.
class WsConfig {
  WsConfig._();

  /// From the "أحداث WebSocket" doc: wss://<host>/app/<reverb-app-key>
  static const String socketUrl =
      'wss://emergency-grad.duckdns.org/app/wgklhwlt5ltb79pducbi';

  /// See the assumption flag above.
  static const String broadcastAuthUrl =
      'https://emergency-grad.duckdns.org/api/broadcasting/auth';

  static const int pusherProtocolVersion = 7;

  /// How long to wait after sending `pusher:subscribe` before treating the
  /// channel as failed if no `subscription_succeeded` arrived. Needed
  /// because a socket that's connected overall can still have ONE
  /// channel's subscription silently fail (bad auth response, etc.) with
  /// no error visible at the socket level.
  static const Duration subscribeTimeout = Duration(seconds: 8);
}

enum WsConnectionStatus { disconnected, connecting, connected, unavailable }

/// One decoded realtime event, already unwrapped from Pusher's envelope.
class PusherEvent {
  final String channel;

  /// e.g. "message.sent" — CONFIRMED from live logs to arrive WITHOUT a
  /// leading dot, despite the API doc's note about using one "عند
  /// الاستماع" (when listening). That note describes a Laravel-Echo
  /// client-side convention (`.listen('.message.sent', ...)` tells Echo's
  /// JS client not to auto-prefix a namespace) — it isn't the literal wire
  /// event name. Since this reads the raw protocol directly (no Echo
  /// involved), consumers should match on the bare name; see ChatCubit's
  /// _onRealtimeEvent for where that's handled.
  final String event;
  final Map<String, dynamic> data;

  const PusherEvent({
    required this.channel,
    required this.event,
    required this.data,
  });

  @override
  String toString() => 'PusherEvent($channel, $event, $data)';
}

/// A handle to one subscribed channel — filters the shared event stream so
/// callers don't have to check `channel ==` themselves.
class ChannelSubscription {
  ChannelSubscription._(this.channelName, this.events);
  final String channelName;
  final Stream<PusherEvent> events;
}

/// Whether a specific channel's subscription is confirmed live (true) or
/// known/assumed failed (false) — separate from overall socket health,
/// since the raw socket can stay "connected" even if one channel's private
/// auth silently fails.
class ChannelStatus {
  final String channel;
  final bool subscribed;
  const ChannelStatus(this.channel, this.subscribed);
}

/// Single shared socket for the whole app. Chat and (later) SOS realtime
/// alerts both subscribe through [instance] instead of each opening their
/// own connection.
class WebSocketService {
  WebSocketService._internal();
  static final WebSocketService instance = WebSocketService._internal();

  WebSocketChannel? _channel;
  StreamSubscription? _socketSub;
  final _controller = StreamController<PusherEvent>.broadcast();
  final _statusController = StreamController<WsConnectionStatus>.broadcast();
  final _channelStatusController = StreamController<ChannelStatus>.broadcast();

  WsConnectionStatus _status = WsConnectionStatus.disconnected;
  Stream<WsConnectionStatus> get connectionStatus => _statusController.stream;
  WsConnectionStatus get status => _status;

  /// NEW — per-channel subscription success/failure, independent of
  /// overall socket status. This is what should actually drive a "go to
  /// polling fallback" decision, not just `connectionStatus`.
  Stream<ChannelStatus> get channelStatus => _channelStatusController.stream;

  String? _socketId;

  /// Channels the app WANTS subscribed, regardless of connection state.
  /// Survives disconnects — re-sent automatically once reconnected.
  final Set<String> _desiredChannels = {};

  /// Channels actually confirmed subscribed on the current live socket.
  final Set<String> _liveChannels = {};

  /// NEW — one pending "did this channel ever confirm?" timer per channel,
  /// started right after sending pusher:subscribe, cancelled the moment a
  /// subscription_succeeded for that channel arrives.
  final Map<String, Timer> _subscribeTimeoutTimers = {};

  Timer? _reconnectTimer;
  Timer? _activityTimer;
  int _reconnectAttempt = 0;
  bool _manuallyDisconnected = false;

  final Dio _authDio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 10),
  ));
  final TokenStorage _tokenStorage = TokenStorage();

  /// Opens the socket if not already open/opening. Safe to call repeatedly
  /// — subscribeToPrivateChannel() calls this for you.
  Future<void> connect() async {
    if (_status == WsConnectionStatus.connected ||
        _status == WsConnectionStatus.connecting) {
      return;
    }
    _manuallyDisconnected = false;
    _setStatus(WsConnectionStatus.connecting);

    try {
      final uri = Uri.parse(
        '${WsConfig.socketUrl}?protocol=${WsConfig.pusherProtocolVersion}'
        '&client=soteria-flutter&version=1.0',
      );
     // debugPrint('[WS] connecting to $uri');
      _channel = WebSocketChannel.connect(uri);
      _socketSub = _channel!.stream.listen(
        _onRawMessage,
        onDone: () {
         // debugPrint('[WS] socket closed (onDone)');
          _onSocketClosed();
        },
        onError: (error, stackTrace) {
        //  debugPrint('[WS] socket error: $error');
          _onSocketClosed();
        },
        cancelOnError: true,
      );
    } catch (e) {
     // debugPrint('[WS] connect() threw: $e');
      _scheduleReconnect();
    }
  }

  /// Fully tears the socket down. Only call this on logout — while any
  /// feature (chat, SOS) might still want its channel, prefer [unsubscribe].
  void disconnect() {
   // debugPrint('[WS] disconnect() called');
    _manuallyDisconnected = true;
    _reconnectTimer?.cancel();
    _activityTimer?.cancel();
    for (final t in _subscribeTimeoutTimers.values) {
      t.cancel();
    }
    _subscribeTimeoutTimers.clear();
    _socketSub?.cancel();
    _channel?.sink.close(ws_status.normalClosure);
    _channel = null;
    _socketId = null;
    _desiredChannels.clear();
    _liveChannels.clear();
    _setStatus(WsConnectionStatus.disconnected);
  }

  /// Subscribes to a private channel. [channelName] MUST already include
  /// the "private-" prefix, e.g. "private-emergency-group.11". Idempotent.
  ChannelSubscription subscribeToPrivateChannel(String channelName) {
    //debugPrint('[WS] subscribeToPrivateChannel($channelName) requested, '
   //     'current status=$_status, socketId=$_socketId');
    _desiredChannels.add(channelName);
    if (_status == WsConnectionStatus.connected && _socketId != null) {
      _sendSubscribe(channelName);
    } else {
      connect();
    }
    final filtered = _controller.stream.where((e) => e.channel == channelName);
    return ChannelSubscription._(channelName, filtered);
  }

  void unsubscribe(String channelName) {
  //  debugPrint('[WS] unsubscribe($channelName)');
    _desiredChannels.remove(channelName);
    _subscribeTimeoutTimers.remove(channelName)?.cancel();
    if (_liveChannels.remove(channelName)) {
      _send({
        'event': 'pusher:unsubscribe',
        'data': {'channel': channelName},
      });
    }
  }

  // ── internals ──────────────────────────────────────────────────────────

  void _onRawMessage(dynamic raw) {
    _resetActivityTimer();
    Map<String, dynamic> msg;
    try {
      msg = jsonDecode(raw as String) as Map<String, dynamic>;
    } catch (e) {
    //  debugPrint('[WS] failed to decode raw frame: $e — raw was: $raw');
      return;
    }

    final event = msg['event'] as String?;
    if (event == null) return;

    // Pusher sends `data` as either a Map or a JSON-encoded String —
    // normalise to a Map either way.
    Map<String, dynamic> dataMap = const {};
    final rawData = msg['data'];
    if (rawData is String && rawData.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawData);
        if (decoded is Map<String, dynamic>) dataMap = decoded;
      } catch (_) {}
    } else if (rawData is Map<String, dynamic>) {
      dataMap = rawData;
    }

    // Log every non-ping/pong frame — this is the single most useful line
    // for diagnosing "I don't get their messages": if `.message.sent`
    // never shows up here at all while the other person is actively
    // sending, the problem is upstream of our app entirely (subscription
    // never succeeded, or the server isn't broadcasting to this socket).
    if (event != 'pusher:ping' && event != 'pusher:pong') {
     // debugPrint('[WS] recv event="$event" channel="${msg['channel']}" '
      //    'data=$dataMap');
    }

    switch (event) {
      case 'pusher:connection_established':
        _socketId = dataMap['socket_id'] as String?;
      //  debugPrint('[WS] connection_established, socket_id=$_socketId');
        _setStatus(WsConnectionStatus.connected);
        _reconnectAttempt = 0;
        for (final ch in _desiredChannels) {
          _sendSubscribe(ch);
        }
        return;
      case 'pusher:ping':
        _send({'event': 'pusher:pong', 'data': {}});
        return;
      case 'pusher:pong':
        return;
      case 'pusher:error':
      //  debugPrint('[WS] pusher:error frame: $dataMap');
        _setStatus(WsConnectionStatus.unavailable);
        return;
      case 'pusher_internal:subscription_succeeded':
      case 'pusher:subscription_succeeded':
        final ch = msg['channel'] as String?;
      //  debugPrint('[WS] subscription_succeeded for "$ch"');
        if (ch != null) {
          _liveChannels.add(ch);
          _subscribeTimeoutTimers.remove(ch)?.cancel();
          _channelStatusController.add(ChannelStatus(ch, true));
        }
        return;
      case 'pusher:subscription_error':
        // Auth rejected (403) or malformed — this channel just won't
        // receive events. This is the #1 candidate for "messages never
        // arrive live" — the data payload usually contains the real
        // reason (status code / message from the auth endpoint).
        final ch = msg['channel'] as String?;
       // debugPrint('[WS] subscription_error for "$ch": $dataMap');
        if (ch != null) {
          _subscribeTimeoutTimers.remove(ch)?.cancel();
          _channelStatusController.add(ChannelStatus(ch, false));
        }
        return;
    }

    final channel = msg['channel'] as String?;
    if (channel == null) return;
    _controller.add(PusherEvent(channel: channel, event: event, data: dataMap));
  }

  Future<void> _sendSubscribe(String channelName) async {
    final socketId = _socketId;
    if (socketId == null) {
     // debugPrint('[WS] _sendSubscribe($channelName) skipped — no socketId yet');
      return; // will be retried once connected
    }
    try {
      final token = await _tokenStorage.readAuthToken();
     // debugPrint('[WS] POST ${WsConfig.broadcastAuthUrl} '
      //    'socket_id=$socketId channel_name=$channelName '
      //    'hasToken=${token != null}');

      final response = await _authDio.post(
        WsConfig.broadcastAuthUrl,
        data: {'socket_id': socketId, 'channel_name': channelName},
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: {
            'Accept': 'application/json',
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );

     // debugPrint('[WS] broadcasting/auth responded ${response.statusCode}: '
      //    '${response.data}');

      final body = response.data;
      final auth = body is Map ? body['auth'] as String? : null;
      if (auth == null) {
       // debugPrint('[WS] broadcasting/auth response had no "auth" key — '
         //   'treating $channelName as failed');
        _channelStatusController.add(ChannelStatus(channelName, false));
        return;
      }

      _send({
        'event': 'pusher:subscribe',
        'data': {'channel': channelName, 'auth': auth},
      });
      //debugPrint('[WS] sent pusher:subscribe for $channelName, '
        //  'waiting up to ${WsConfig.subscribeTimeout.inSeconds}s for confirmation');

      _subscribeTimeoutTimers.remove(channelName)?.cancel();
      _subscribeTimeoutTimers[channelName] = Timer(WsConfig.subscribeTimeout, () {
      //  debugPrint('[WS] TIMED OUT waiting for subscription_succeeded on '
      //      '$channelName — treating as failed');
        _channelStatusController.add(ChannelStatus(channelName, false));
      });
    } catch (e) {
      // Auth call itself failed (network/403/404/etc) — this is exactly
      // what happens if the broadcastAuthUrl above is wrong.
      //debugPrint('[WS] broadcasting/auth call threw for $channelName: $e');
      _channelStatusController.add(ChannelStatus(channelName, false));
    }
  }

  void _send(Map<String, dynamic> message) {
    _channel?.sink.add(jsonEncode(message));
  }

  void _onSocketClosed() {
    _liveChannels.clear();
    _setStatus(_manuallyDisconnected
        ? WsConnectionStatus.disconnected
        : WsConnectionStatus.unavailable);
    if (!_manuallyDisconnected) _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_manuallyDisconnected) return;
    _reconnectTimer?.cancel();
    _reconnectAttempt++;
    const delays = [2, 4, 8, 16, 30];
    final delaySeconds = delays[(_reconnectAttempt - 1).clamp(0, delays.length - 1)];
   // debugPrint('[WS] reconnecting in ${delaySeconds}s (attempt $_reconnectAttempt)');
    _reconnectTimer = Timer(Duration(seconds: delaySeconds), connect);
  }

  void _resetActivityTimer() {
    // Reverb closes idle sockets around ~30s of silence — ping a little
    // before that so we're never the side that goes quiet first.
    _activityTimer?.cancel();
    _activityTimer = Timer(const Duration(seconds: 25), () {
      _send({'event': 'pusher:ping', 'data': {}});
    });
  }

  void _setStatus(WsConnectionStatus s) {
   // debugPrint('[WS] status: $_status -> $s');
    _status = s;
    _statusController.add(s);
  }
}