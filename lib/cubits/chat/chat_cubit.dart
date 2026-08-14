import 'dart:async';
//import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/api_exception.dart';
import '../../core/token_storage.dart';
import '../../core/websocket_service.dart';
import '../../models/chat_group_info.dart';
import '../../models/chat_message.dart';
import '../../repositories/chat_repository.dart';
import 'chat_state.dart';
import 'dart:io';
import '../../core/server_time.dart' show parseServerDateTime;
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
  StreamSubscription<ChannelStatus>? _channelStatusSub;

  Timer? _presenceTimer;
  Timer? _pollTimer;
  Timer? _typingStopTimer;
  bool _typingActive = false;

  final Map<int, String> _typingUsers = {}; // userId -> name
  final Set<String> _markedReadIds = {}; // avoid re-sending mark-read for the same id
  Set<String> _locallyReportedIds = {}; // NEW — see TokenStorage.readReportedMessageIds

  Future<void> loadMessages() async {
    if (isClosed) return;
    emit(state.copyWith(status: ChatStatus.loading));

    _myId ??= await _tokenStorage.readId();
    _myEmail ??= await _tokenStorage.readEmail();
    _myName ??= await _tokenStorage.readName();
    if (_locallyReportedIds.isEmpty) {
      _locallyReportedIds = await _tokenStorage.readReportedMessageIds(); // NEW
    }

    // NEW — the real group name and member roster. Both are best-effort:
    // this is what was missing before, which is why the header showed
    // hardcoded placeholder text no matter what. Neither failing should
    // block the actual chat from loading — the header just falls back to
    // generic text until they succeed.
    String? groupName = state.groupName;
    List<GroupMember> members = state.members;

    try {
      final chats = await _repository.listMyChats();
      ChatContextSummary? home;
      for (final c in chats) {
        if (c.context == 'home') {
          home = c;
          break;
        }
      }
      groupName = home?.groupName ?? groupName;
      _groupId ??= home?.groupId;
    } catch (_) {
      // fall through — messages endpoint below still works without this
    }

    try {
      members = await _repository.getHomeGroupMembers();
    } catch (_) {
      // fall through — header just shows no subtitle until this succeeds
    }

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
          .map(_applyLocalReportFlag) // NEW
          .toList();

      _groupId ??= page.groupId ?? firstPage.groupId;

      emit(state.copyWith(
        status: ChatStatus.loaded,
        messages: messages,
        currentPage: page.currentPage,
        hasMoreOlder: page.currentPage > 1,
        groupId: _groupId,
        groupName: groupName,
        members: members,
        myId: _myId,
      ));

      if (_groupId != null) {
        _subscribeRealtime(_groupId!);
        _startPresenceHeartbeat();
        _markVisibleAsRead();
      }
      // If _groupId is still null here, neither "List My Chats" nor the
      // chat-page metadata gave us one for this server response — chat
      // still works over REST, it just won't go realtime until
      // sendMessage() manages to learn the id another way.
    } on ApiException catch (e) {
      if (isClosed) return;

      if (e.statusCode == 403) {
        emit(state.copyWith(
          status: ChatStatus.noHomeGroup,
          groupName: groupName,
          members: members,
          myId: _myId,
        ));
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
          .map(_applyLocalReportFlag) // NEW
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

  /// Same optimistic-then-reconcile pattern as [sendMessage], for a single
  /// image (the server only accepts one `attachment` per message).
  ///
  /// NOTE: your repository's TODO says the server's attachment JSON shape
  /// isn't confirmed yet — so instead of trusting chatMessageFromDto() for
  /// the confirmed message the way sendMessage() does, we keep the local
  /// imageUrl/fileName/fileSize and only take `id` back from the server.
  /// Once the real response shape is confirmed, this can switch to full
  /// chatMessageFromDto(dto, ...) like the text path does.
  Future<void> sendImage(File file, {String? caption}) async {
    if (state.isSending) return;

    _sendTypingStop();

    final optimisticId = 'local-${DateTime.now().microsecondsSinceEpoch}';
    final trimmedCaption = caption?.trim();

    final optimistic = ChatMessage(
      id: optimisticId,
      sender: MessageSender.me,
      type: MessageType.image,
      text: (trimmedCaption != null && trimmedCaption.isNotEmpty) ? trimmedCaption : null,
      imageUrl: file.path, // local path — _ImageBubble already previews this
      fileName: file.path.split('/').last,
      fileSize: await _formatFileSize(file),
      time: _nowLabel(),
      isRead: false,
    );
    emit(state.copyWith(isSending: true, messages: [...state.messages, optimistic]));

    try {
      final dto = await _repository.sendHomeMessageWithImage(file, caption: trimmedCaption);
      if (isClosed) return;

      final confirmed = ChatMessage(
        id: dto.id,
        sender: MessageSender.me,
        type: MessageType.image,
        text: optimistic.text,
        imageUrl: optimistic.imageUrl,
        fileName: optimistic.fileName,
        fileSize: optimistic.fileSize,
        time: optimistic.time,
        isRead: false,
      );
      final updated = state.messages.map((m) => m.id == optimisticId ? confirmed : m).toList();
      emit(state.copyWith(isSending: false, messages: updated));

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
      // ignore: avoid_print
      print('sendImage unexpected error: $e\n$st');
      final rolledBack = state.messages.where((m) => m.id != optimisticId).toList();
      emit(state.copyWith(
        isSending: false,
        status: ChatStatus.failure,
        messages: rolledBack,
        errorMessage: 'Could not send image. Please try again.',
      ));
    }
  }

  Future<String> _formatFileSize(File file) async {
    try {
      final bytes = await file.length();
      if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
      return '${(bytes / 1024).ceil()} KB';
    } catch (_) {
      return '';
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

    // NEW — this is the actual fix for messages from the other person
    // silently never arriving: the socket can report "connected" even
    // when THIS channel's private-auth subscription failed. Polling now
    // turns on/off based on whether the channel itself is confirmed
    // subscribed, not just whether the raw socket is up.
    _channelStatusSub = _ws.channelStatus.listen((cs) {
      if (isClosed || cs.channel != channelName) return;
      if (cs.subscribed) {
        _stopPollingFallback();
      } else {
        _startPollingFallback();
      }
    });

    _wsStatusSub = _ws.connectionStatus.listen((status) {
      if (isClosed) return;
      emit(state.copyWith(wsStatus: status));
      if (status == WsConnectionStatus.unavailable) {
        _startPollingFallback();
      }
      // Deliberately NOT stopping polling on `connected` anymore — that
      // only means the base socket is up, not that OUR channel actually
      // subscribed. _channelStatusSub above is the one that turns polling
      // off, once this specific channel is confirmed live.
    });
    if (!isClosed) emit(state.copyWith(wsStatus: _ws.status));
  }

  void _onRealtimeEvent(PusherEvent event) {
    if (isClosed) return;
    //debugPrint('[ChatCubit] realtime event: ${event.event}');

    // FIXED — this was the actual bug: the server sends bare event names
    // ("message.sent", "user.typing" — confirmed from live logs), not
    // ".message.sent" with a leading dot. The dot in the API doc describes
    // a Laravel-Echo-client listening convention ("don't auto-prefix a
    // namespace"), not the literal wire event name. We read the raw
    // protocol ourselves (no Echo involved), so we match the real name.
    // Stripping an optional leading dot here keeps this working either
    // way, in case some other event type turns out to still have one.
    final name = event.event.startsWith('.') ? event.event.substring(1) : event.event;

    switch (name) {
      case 'message.sent':
        _handleMessageSent(event.data);
        break;
      case 'message.deleted':
        _handleMessageDeleted(event.data);
        break;
      case 'messages.read':
        _handleMessagesRead(event.data);
        break;
      case 'user.typing':
        _handleUserTyping(event.data);
        break;
      case 'user.presence':
        _handlePresence(event.data);
        break;
      case 'message.spam-toggled':
        // No UI surface for this yet — safe no-op hook to build on later.
        break;
    }
  }

  void _handleMessageSent(Map<String, dynamic> data) {
    final dto = ChatMessageDto.fromJson(data);
    // If it's my own message, ignore – we already have it optimistically
    if (dto.senderId == _myId) return;
   // OLDCOMMENT: DEBUG — if dto.id keeps printing as an empty string, the payload's
    //OLDCOMMENT: id field isn't where ChatMessageDto.fromJson expects it, and every
    //OLDCOMMENT: message after the first ends up wrongly deduped against a prior
    //OLDCOMMENT: empty-id placeholder. Remove once confirmed fine.
    //OLDCOMMENT:debugPrint('[ChatCubit] message.sent id="${dto.id}" '
     //OLDCOMMENT:   'sender=${dto.senderName} alreadyHave=$alreadyHave');
    final alreadyHave = state.messages.any((m) => m.id == dto.id);
    if (alreadyHave) return;

    final msg = chatMessageFromDto(dto, myId: _myId, myEmail: _myEmail, myName: _myName);
    emit(state.copyWith(messages: [...state.messages, msg]));

    if (msg.sender == MessageSender.other) {
      _markVisibleAsRead();
    }

    _upsertMemberFromSender(dto);
  }

  /// Keeps the member roster fresh using whatever a message's own `sender`
  /// object tells us (id/name/avatar/online/last_seen) — a nice bonus on
  /// top of `.user.presence`, and it also covers a member who joined after
  /// we already fetched the initial roster.
  void _upsertMemberFromSender(ChatMessageDto dto) {
    if (dto.senderId == null) return;
    final idx = state.members.indexWhere((m) => m.id == dto.senderId);

    if (idx == -1) {
      final newMember = GroupMember(
        id: dto.senderId!,
        name: dto.senderName ?? 'Member',
        avatarUrl: dto.senderAvatarUrl,
        isOnline: dto.senderIsOnline,
        lastSeenAt: dto.senderLastSeenAt,
      );
      emit(state.copyWith(members: [...state.members, newMember]));
      return;
    }

    final current = state.members[idx];
    if (current.isOnline == dto.senderIsOnline &&
        (dto.senderLastSeenAt == null || current.lastSeenAt == dto.senderLastSeenAt)) {
      return; // nothing changed — skip an unnecessary emit
    }
    final updated = [...state.members];
    updated[idx] = current.copyWith(
      isOnline: dto.senderIsOnline,
      lastSeenAt: dto.senderLastSeenAt ?? current.lastSeenAt,
    );
    emit(state.copyWith(members: updated));
  }

  /// `.user.presence` payload assumed as `{ user: {id, name}, is_online,
  /// last_seen_at }` — matches the same fields used elsewhere; adjust the
  /// keys here if a live sample shows otherwise.
  void _handlePresence(Map<String, dynamic> data) {
    final user = data['user'];
    if (user is! Map) return;
    final userId = int.tryParse('${user['id']}');
    if (userId == null) return;

    final isOnline = data['is_online'] == true;
    final lastSeenRaw = data['last_seen_at']?.toString();
    final lastSeen = lastSeenRaw != null ? parseServerDateTime(lastSeenRaw) : null;

    final idx = state.members.indexWhere((m) => m.id == userId);
    if (idx == -1) return; // unknown member — roster will pick them up next load

    final updated = [...state.members];
    updated[idx] = updated[idx].copyWith(
      isOnline: isOnline,
      lastSeenAt: lastSeen ?? updated[idx].lastSeenAt,
    );
    emit(state.copyWith(members: updated));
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
          .map(_applyLocalReportFlag) // NEW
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

  // NEW — unions the server's is_reported_spam with what we remember
  // locally, since the server field alone can't tell us "did I report
  // this" (see TokenStorage.readReportedMessageIds's doc comment).
  ChatMessage _applyLocalReportFlag(ChatMessage m) => _locallyReportedIds.contains(m.id)
      ? m.copyWith(isReportedSpam: true)
      : m;

  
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
    _channelStatusSub?.cancel();
    if (_typingActive) _repository.sendTyping(false);
    // Unsubscribe our channel only — WebSocketService.instance is shared
    // app-wide (e.g. for SOS realtime later), so we never disconnect() it
    // here.
    if (_channelName != null) _ws.unsubscribe(_channelName!);
    return super.close();
  }

  // ── NEW — spam reporting ────────────────────────────────────────────────

  /// Reports [message]'s sender for spam via POST /emergency/reports.
  ///
  /// Throws [ApiException] on failure (invalid message, duplicate report,
  /// network error, etc.) — community_chat_screen.dart catches it and shows
  /// the message in a SnackBar, same pattern as everywhere else in the app.
  /// On success, marks the message as reported locally so the bubble can
  /// reflect that immediately without waiting for a fresh page load.
  Future<void> reportMessage(ChatMessage message, {String? details}) async {
    final reportedId = message.senderId;
    final messageId = int.tryParse(message.id);

    // Guards against: a DTO that arrived with no sender id, or a message
    // that's still an optimistic "local-..." id (hasn't round-tripped the
    // server yet, so it has no real message_id to report against).
    if (reportedId == null || messageId == null) {
      throw const ApiException(
        "This message can't be reported yet — please wait a moment and try again.",
      );
    }

    await _repository.reportSpamMessage(
      reportedId: messageId,
      messageId: messageId,
      details: (details != null && details.trim().isNotEmpty)
          ? details.trim()
          : 'Reported from chat',
    );

    // NEW — persist so the "Reported" state survives a reload/app restart,
    // since the server's is_reported_spam field won't reflect this (it's
    // staff-only — see reportSpamMessage's doc comment in ChatRepository).
    _locallyReportedIds.add(message.id);
    await _tokenStorage.addReportedMessageId(message.id);

    if (isClosed) return;
    emit(state.copyWith(
      messages: state.messages.map(_applyLocalReportFlag).toList(),
    ));
  }
}