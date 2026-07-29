import 'package:equatable/equatable.dart';
import '../../core/websocket_service.dart' show WsConnectionStatus;
import '../../models/chat_message.dart';

enum ChatStatus {
  initial,
  loading,
  loaded,
  noHomeGroup, // 403 — verified, but not (yet) in an active home group
  failure,
}

class ChatState extends Equatable {
  final ChatStatus status;
  final List<ChatMessage> messages;
  final bool isSending;
  final String? errorMessage;
  final int currentPage;
  final bool hasMoreOlder;
  final bool isLoadingMore;

  final int? groupId; // NEW — which realtime channel we're subscribed to
  final List<String> typingUserNames; // NEW — for a "X is typing…" line
  final WsConnectionStatus wsStatus; // NEW — drives the polling fallback

  const ChatState({
    this.status = ChatStatus.initial,
    this.messages = const [],
    this.isSending = false,
    this.errorMessage,
    this.currentPage = 1,
    this.hasMoreOlder = false,
    this.isLoadingMore = false,
    this.groupId,
    this.typingUserNames = const [],
    this.wsStatus = WsConnectionStatus.disconnected,
  });

  ChatState copyWith({
    ChatStatus? status,
    List<ChatMessage>? messages,
    bool? isSending,
    String? errorMessage,
    int? currentPage,
    bool? hasMoreOlder,
    bool? isLoadingMore,
    int? groupId,
    List<String>? typingUserNames,
    WsConnectionStatus? wsStatus,
  }) {
    return ChatState(
      status: status ?? this.status,
      messages: messages ?? this.messages,
      isSending: isSending ?? this.isSending,
      errorMessage: errorMessage,
      currentPage: currentPage ?? this.currentPage,
      hasMoreOlder: hasMoreOlder ?? this.hasMoreOlder,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      groupId: groupId ?? this.groupId,
      typingUserNames: typingUserNames ?? this.typingUserNames,
      wsStatus: wsStatus ?? this.wsStatus,
    );
  }

  @override
  List<Object?> get props => [
        status,
        messages,
        isSending,
        errorMessage,
        currentPage,
        hasMoreOlder,
        isLoadingMore,
        groupId,
        typingUserNames,
        wsStatus,
      ];
}