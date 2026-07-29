import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/api_exception.dart';
import '../../core/token_storage.dart';
import '../../core/websocket_service.dart';
import '../../models/chat_message.dart';
import '../../repositories/chat_repository.dart';
import 'chat_state.dart';

/// Drives CommunityChatScreen — home-group text chat only.
class ChatCubit extends Cubit<ChatState> {
  ChatCubit({
    ChatRepository? repository,
    TokenStorage? tokenStorage,
    WebSocketService? webSocketService,
  })  : _repository = repository ?? ChatRepository(),
        _tokenStorage = tokenStorage ?? TokenStorage(),
        _ws = webSocketService ?? WebSocketService.instance,
        super(const ChatState());

  final ChatRepository _repository;
  final TokenStorage _tokenStorage;
  final WebSocketService _ws;

  String? _myEmail;
  String? _myName;
  int? _myId;

  int? _groupId;
  String? _channelName;
  StreamSubscription<PusherEvent>? _eventsSub;
  StreamSubscription<WsConnectionStatus>? _wsStatusSub;

  Timer? _presenceTimer;
  Timer? _pollTimer;
  Timer? _typingStopTimer;
  bool _typingActive = false;

  final Map<int, String> _typingUsers = {}; // userId -> name
  final Set<String> _markedReadIds = {}; // avoid re-sending mark-read for the same id

  Future<void> loadMessages() async {
    if (isClosed) return;
    emit(state.copyWith(status: ChatStatus.loading));

    _myId ??= await _tokenStorage.readId();
    _myEmail ??= await _tokenStorage.readEmail();
    _myName ??= await _tokenStorage.readName();

    try {
      final firstPage = await _repository.getHomeMessages(page: 1);
      if (isClosed) return;

      final targetPage = firstPage.lastPage;
      final page = targetPage == 1
          ? firstPage
          : await _repository.getHomeMessages(page: targetPage);
      if (isClosed) return;

      final messages = page.messages
          .map((dto) => chatMessageFromDto(
                dto,
                myId: _myId,
                myEmail: _myEmail,
                myName: _myName,
              ))
          .toList();

      _groupId = page.groupId ?? firstPage.groupId;

      emit(state.copyWith(
        status: ChatStatus.loaded,
        messages: messages,
        currentPage: page.currentPage,
        hasMoreOlder: page.currentPage > 1,
        groupId: _groupId,
      ));

      if (_groupId != null) {
        _subscribeRealtime(_groupId!);
        _startPresenceHeartbeat();
        _markVisibleAsRead();
      }
      // If _groupId is still null here, the `meta.group_id` /
      // per-message `group_id` assumption didn't pan out for this
      // response — chat still works over REST, it just won't go
      // realtime until sendMessage() manages to learn the id another way.
    } on ApiException catch (e) {
      if (isClosed) return;

      if (e.statusCode == 403) {
        emit(state.copyWith(status: ChatStatus.noHomeGroup));
      } else {
        emit(state.copyWith(
          status: ChatStatus.failure,
          errorMessage: e.message,
        ));
      }
    }
  }

  Future<void> loadOlderMessages() async {
    if (!state.hasMoreOlder || state.isLoadingMore || isClosed) return;

    final olderPage = state.currentPage - 1;

    if (olderPage < 1) {
      if (isClosed) return;
      emit(state.copyWith(hasMoreOlder: false));
      return;
    }

    emit(state.copyWith(isLoadingMore: true));

    try {
      final page = await _repository.getHomeMessages(page: olderPage);

      if (isClosed) return;

      final older = page.messages
          .map((dto) => chatMessageFromDto(
                dto,
                myId: _myId,
                myEmail: _myEmail,
                myName: _myName,
              ))
          .toList();

      emit(state.copyWith(
        isLoadingMore: false,
        messages: [...older, ...state.messages],
        currentPage: page.currentPage,
        hasMoreOlder: page.currentPage > 1,
      ));
    } on ApiException catch (e) {
      if (isClosed) return;

      emit(state.copyWith(
        isLoadingMore: false,
        errorMessage: e.message,
      ));
    }
  }

  /// Optimistically appends the message so the bubble shows immediately,
  /// then reconciles with the server's copy (id/time may change) — or
  /// rolls it back on failure.
  Future<void> sendMessage(String content) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty || state.isSending) return;

    _sendTypingStop(); // sending implies "done typing"

    final optimisticId = 'local-${DateTime.now().microsecondsSinceEpoch}';
    final optimistic = ChatMessage(
      id: optimisticId,
      sender: MessageSender.me,
      type: MessageType.text,
      text: trimmed,
      time: _nowLabel(),
      isRead: false,
    );
    emit(state.copyWith(isSending: true, messages: [...state.messages, optimistic]));

    try {
      final dto = await _repository.sendHomeMessage(trimmed);
      if (isClosed) return;

      final confirmed = chatMessageFromDto(dto, myEmail: _myEmail, myName: _myName, myId: _myId);
      final updated =
          state.messages.map((m) => m.id == optimisticId ? confirmed : m).toList();
      emit(state.copyWith(isSending: false, messages: updated));

      // Fallback way to learn groupId in case loadMessages's meta.group_id
      // assumption didn't hold for this server response.
      if (_groupId == null && dto.groupId != null) {
        _groupId = dto.groupId;
        emit(state.copyWith(groupId: _groupId));
        _subscribeRealtime(_groupId!);
        _startPresenceHeartbeat();
      }
    } on ApiException catch (e) {
      if (isClosed) return;
      final rolledBack = state.messages.where((m) => m.id != optimisticId).toList();
      emit(state.copyWith(
        isSending: false,
        status: ChatStatus.failure,
        messages: rolledBack,
        errorMessage: e.message,
      ));
    } catch (e, st) {
      // Catches parsing/runtime errors (e.g. a field-name mismatch) that
      // aren't ApiException — without this, isSending gets stuck at
      // `true` and every future sendMessage() silently no-ops.
      // ignore: avoid_print
      print('sendMessage unexpected error: $e\n$st');
      final rolledBack = state.messages.where((m) => m.id != optimisticId).toList();
      emit(state.copyWith(
        isSending: false,
        status: ChatStatus.failure,
        messages: rolledBack,
        errorMessage: 'Could not send message. Please try again.',
      ));
    }
  }

  // ── NEW — typing indicator ─────────────────────────────────────────────
  // Call from the message TextField's onChanged in community_chat_screen.dart.

  void onTypingTextChanged(String text) {
    if (_groupId == null) return;

    if (text.trim().isEmpty) {
      _sendTypingStop();
      return;
    }
    if (!_typingActive) {
      _typingActive = true;
      _repository.sendTyping(true);
    }
    // No explicit "stopped typing" signal from a text field when the user
    // just pauses without clearing the box — auto-stop after a few
    // seconds of silence, same as most chat apps.
    _typingStopTimer?.cancel();
    _typingStopTimer = Timer(const Duration(seconds: 3), _sendTypingStop);
  }

  void _sendTypingStop() {
    _typingStopTimer?.cancel();
    if (_typingActive) {
      _typingActive = false;
      _repository.sendTyping(false);
    }
  }

  // ── NEW — realtime wiring ───────────────────────────────────────────────

  void _subscribeRealtime(int groupId) {
    if (_channelName != null) return; // already subscribed
    final channelName = 'private-emergency-group.$groupId';
    _channelName = channelName;

    final sub = _ws.subscribeToPrivateChannel(channelName);
    _eventsSub = sub.events.listen(_onRealtimeEvent);

    _wsStatusSub = _ws.connectionStatus.listen((status) {
      if (isClosed) return;
      emit(state.copyWith(wsStatus: status));
      if (status == WsConnectionStatus.unavailable) {
        _startPollingFallback();
      } else if (status == WsConnectionStatus.connected) {
        _stopPollingFallback();
      }
    });
    if (!isClosed) emit(state.copyWith(wsStatus: _ws.status));
  }

  void _onRealtimeEvent(PusherEvent event) {
    if (isClosed) return;
    switch (event.event) {
      case '.message.sent':
        _handleMessageSent(event.data);
        break;
      case '.message.deleted':
        _handleMessageDeleted(event.data);
        break;
      case '.messages.read':
        _handleMessagesRead(event.data);
        break;
      case '.user.typing':
        _handleUserTyping(event.data);
        break;
      case '.message.spam-toggled':
      case '.user.presence':
        // No UI surface for these yet in community_chat_screen.dart —
        // safe no-op hook to build on later.
        break;
    }
  }

  void _handleMessageSent(Map<String, dynamic> data) {
    final dto = ChatMessageDto.fromJson(data);
    // Doc: "أضف الرسالة للقائمة (تجنّب تكرار id)" — dedupe by id, which
    // also covers our own message echoing back to us over the socket.
    if (state.messages.any((m) => m.id == dto.id)) return;

    final msg = chatMessageFromDto(dto, myId: _myId, myEmail: _myEmail, myName: _myName);
    emit(state.copyWith(messages: [...state.messages, msg]));

    if (msg.sender == MessageSender.other) {
      _markVisibleAsRead();
    }
  }

  void _handleMessageDeleted(Map<String, dynamic> data) {
    final id = data['id']?.toString();
    if (id == null) return;
    emit(state.copyWith(
      messages: state.messages.where((m) => m.id != id).toList(),
    ));
  }

  void _handleMessagesRead(Map<String, dynamic> data) {
    final entries = (data['messages'] is List) ? data['messages'] as List : const [];
    final readIds = <String>{};
    for (final e in entries) {
      if (e is! Map) continue;
      final readCount = int.tryParse('${e['read_count'] ?? 0}') ?? 0;
      final recipientCount = int.tryParse('${e['recipient_count'] ?? 0}') ?? 0;
      final id = e['message_id']?.toString();
      // A message counts as "read" (double tick) once everyone it was
      // sent to has read it — adjust here if you'd rather show the tick
      // as soon as at least one person has read it.
      if (id != null && recipientCount > 0 && readCount >= recipientCount) {
        readIds.add(id);
      }
    }
    if (readIds.isEmpty) return;
    emit(state.copyWith(
      messages: state.messages
          .map((m) => readIds.contains(m.id) ? m.copyWith(isRead: true) : m)
          .toList(),
    ));
  }

  void _handleUserTyping(Map<String, dynamic> data) {
    final user = data['user'];
    if (user is! Map) return;
    final userId = int.tryParse('${user['id']}');
    final name = user['name']?.toString();
    if (userId == null || name == null || userId == _myId) return;

    final typing = data['typing'] == true;
    if (typing) {
      _typingUsers[userId] = name;
    } else {
      _typingUsers.remove(userId);
    }
    if (!isClosed) {
      emit(state.copyWith(typingUserNames: _typingUsers.values.toList()));
    }
  }

  // ── NEW — presence heartbeat ──────────────────────────────────────────────

  void _startPresenceHeartbeat() {
    _presenceTimer?.cancel();
    _presenceTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      _repository.sendPresence();
    });
  }

  // ── NEW — outgoing read receipts ────────────────────────────────────────

  void _markVisibleAsRead() {
    final unread = state.messages
        .where((m) => m.sender == MessageSender.other)
        .map((m) => m.id)
        .where((id) => !_markedReadIds.contains(id))
        .toList();
    if (unread.isEmpty) return;
    _markedReadIds.addAll(unread);
    final ids = unread.map(int.tryParse).whereType<int>().toList();
    _repository.markRead(ids);
  }

  // ── NEW — REST polling fallback while the socket is unavailable ─────────
  // Per the API doc: "إذا WebSocket فشل: polling GET /emergency/chat?
  // context=home&page=last_page كل 10–15 ثانية".

  void _startPollingFallback() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 12), (_) => _pollLatest());
  }

  void _stopPollingFallback() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> _pollLatest() async {
    if (isClosed) return;
    try {
      final page = await _repository.getHomeMessages(page: state.currentPage);
      if (isClosed) return;
      final incoming = page.messages
          .map((dto) => chatMessageFromDto(dto, myId: _myId, myEmail: _myEmail, myName: _myName))
          .toList();
      final existingIds = state.messages.map((m) => m.id).toSet();
      final newOnes = incoming.where((m) => !existingIds.contains(m.id)).toList();
      if (newOnes.isNotEmpty) {
        emit(state.copyWith(messages: [...state.messages, ...newOnes]));
        _markVisibleAsRead();
      }
    } catch (_) {
      // Stay quiet — this is a background fallback, not a user action.
    }
  }

  String _nowLabel() {
    final t = DateTime.now();
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  @override
  Future<void> close() {
    _presenceTimer?.cancel();
    _pollTimer?.cancel();
    _typingStopTimer?.cancel();
    _eventsSub?.cancel();
    _wsStatusSub?.cancel();
    if (_typingActive) _repository.sendTyping(false);
    // Unsubscribe our channel only — WebSocketService.instance is shared
    // app-wide (e.g. for SOS realtime later), so we never disconnect() it
    // here.
    if (_channelName != null) _ws.unsubscribe(_channelName!);
    return super.close();
  }
}