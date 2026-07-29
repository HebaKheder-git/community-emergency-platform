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
// Usage (see ChatCubit for a full example):
//   final sub = WebSocketService.instance
//       .subscribeToPrivateChannel('private-emergency-group.$groupId');
//   sub.events.listen((e) { switch (e.event) { ... } });
//   ...
//   WebSocketService.instance.unsubscribe('private-emergency-group.$groupId');

import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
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
}

enum WsConnectionStatus { disconnected, connecting, connected, unavailable }

/// One decoded realtime event, already unwrapped from Pusher's envelope.
class PusherEvent {
  final String channel;

  /// e.g. ".message.sent" — the leading dot is intentional (see doc note:
  /// "عند الاستماع استخدموا نقطة قبل اسم الحدث"), so match it literally.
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

  WsConnectionStatus _status = WsConnectionStatus.disconnected;
  Stream<WsConnectionStatus> get connectionStatus => _statusController.stream;
  WsConnectionStatus get status => _status;

  String? _socketId;

  /// Channels the app WANTS subscribed, regardless of connection state.
  /// Survives disconnects — re-sent automatically once reconnected.
  final Set<String> _desiredChannels = {};

  /// Channels actually confirmed subscribed on the current live socket.
  final Set<String> _liveChannels = {};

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
      _channel = WebSocketChannel.connect(uri);
      _socketSub = _channel!.stream.listen(
        _onRawMessage,
        onDone: _onSocketClosed,
        onError: (_, __) => _onSocketClosed(),
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  /// Fully tears the socket down. Only call this on logout — while any
  /// feature (chat, SOS) might still want its channel, prefer [unsubscribe].
  void disconnect() {
    _manuallyDisconnected = true;
    _reconnectTimer?.cancel();
    _activityTimer?.cancel();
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
    _desiredChannels.remove(channelName);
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
    } catch (_) {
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

    switch (event) {
      case 'pusher:connection_established':
        _socketId = dataMap['socket_id'] as String?;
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
        _setStatus(WsConnectionStatus.unavailable);
        return;
      case 'pusher_internal:subscription_succeeded':
      case 'pusher:subscription_succeeded':
        final ch = msg['channel'] as String?;
        if (ch != null) _liveChannels.add(ch);
        return;
      case 'pusher:subscription_error':
        // Auth rejected (403) or malformed — this channel just won't
        // receive events. Callers should treat "no events arriving" +
        // status != connected as a signal to fall back to polling.
        return;
    }

    final channel = msg['channel'] as String?;
    if (channel == null) return;
    _controller.add(PusherEvent(channel: channel, event: event, data: dataMap));
  }

  Future<void> _sendSubscribe(String channelName) async {
    final socketId = _socketId;
    if (socketId == null) return; // will be retried once connected
    try {
      final token = await _tokenStorage.readAuthToken();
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
      final body = response.data;
      final auth = body is Map ? body['auth'] as String? : null;
      if (auth == null) return;

      _send({
        'event': 'pusher:subscribe',
        'data': {'channel': channelName, 'auth': auth},
      });
    } catch (_) {
      // Auth call failed (network/403/etc). Leave unsubscribed — caller's
      // REST polling fallback covers this gap.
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
    _status = s;
    _statusController.add(s);
  }
}