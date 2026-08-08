import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/api_exception.dart';
import '../../core/websocket_service.dart';
import '../../models/app_notification.dart';
import '../../repositories/notification_repository.dart';
import 'notification_state.dart';

/// Drives the bell icon: unread badge + notification list + per-item
/// mark-as-read/navigate + realtime updates.
///
/// `group_chat_message` is filtered out of the list and of realtime
/// inserts everywhere here — see the class-level note on why the badge
/// count itself can't be filtered the same way.
class NotificationCubit extends Cubit<NotificationState> {
  NotificationCubit({NotificationRepository? repository})
      : _repository = repository ?? NotificationRepository(),
        super(const NotificationState());

  final NotificationRepository _repository;
  static const int _perPage = 15;

  StreamSubscription<PusherEvent>? _wsSub;
  String? _channelName;

  /// Call once when the app knows the user is logged in (e.g. HomeScreen.
  /// initState) — populates the badge without opening the list.
  Future<void> loadUnreadCount() async {
    emit(state.copyWith(unreadCountStatus: UnreadCountStatus.loading));
    try {
      final count = await _repository.getUnreadCount();
      emit(state.copyWith(
        unreadCountStatus: UnreadCountStatus.loaded,
        unreadCount: count,
      ));
    } on ApiException catch (_) {
      emit(state.copyWith(unreadCountStatus: UnreadCountStatus.failure));
    }
  }

  /// First page — call when NotificationsScreen opens.
  Future<void> loadNotifications() async {
    emit(state.copyWith(listStatus: NotificationListStatus.loading));
    try {
      final page =
          await _repository.getNotifications(page: 1, perPage: _perPage);
      final items = page.items
          .where((n) => n.type != NotificationType.groupChatMessage)
          .toList();
      emit(state.copyWith(
        listStatus: NotificationListStatus.loaded,
        notifications: items,
        currentPage: page.currentPage,
        lastPage: page.lastPage,
      ));
    } on ApiException catch (e) {
      emit(state.copyWith(
        listStatus: NotificationListStatus.failure,
        errorMessage: e.message,
      ));
    }
  }

  /// Infinite-scroll page 2+. No-ops while already loading or on the last page.
  Future<void> loadMore() async {
    if (state.listStatus == NotificationListStatus.loading ||
        state.listStatus == NotificationListStatus.loadingMore ||
        !state.hasMore) {
      return;
    }
    emit(state.copyWith(listStatus: NotificationListStatus.loadingMore));
    try {
      final page = await _repository.getNotifications(
        page: state.currentPage + 1,
        perPage: _perPage,
      );
      final newItems = page.items
          .where((n) => n.type != NotificationType.groupChatMessage)
          .toList();
      emit(state.copyWith(
        listStatus: NotificationListStatus.loaded,
        notifications: [...state.notifications, ...newItems],
        currentPage: page.currentPage,
        lastPage: page.lastPage,
      ));
    } on ApiException catch (e) {
      emit(state.copyWith(
        listStatus: NotificationListStatus.failure,
        errorMessage: e.message,
      ));
    }
  }

  /// Marks [notification] read: updates it in place, decrements the badge
  /// locally (no endpoint/websocket event exists to re-derive this), and
  /// returns the `navigation` the backend sent back so the caller can route.
  Future<NotificationNavigation?> markAsRead(
      AppNotification notification) async {
    if (notification.isRead) return notification.navigation;
    try {
      final navigation = await _repository.markAsRead(notification.id);
      final updated = state.notifications
          .map((n) => n.id == notification.id ? n.copyWith(isRead: true) : n)
          .toList();
      emit(state.copyWith(
        notifications: updated,
        unreadCount: (state.unreadCount - 1).clamp(0, 1 << 31),
      ));
      return navigation ?? notification.navigation;
    } on ApiException catch (_) {
      // Non-fatal — leave it unread rather than block navigation; the user
      // can still open it, just without the read state synced.
      return notification.navigation;
    }
  }

  /// Call once you have the logged-in user's id (e.g. right where
  /// ChatNotificationListener.instance.start() and FcmService.instance
  /// .start() already get called). Mirrors websocket_service.dart's
  /// leading-dot-stripping — see PusherEvent's doc comment there.
  void startRealtime(int userId) {
    if (_wsSub != null) return; // already running
    _channelName = 'private-user-notifications.$userId';
    final sub =
        WebSocketService.instance.subscribeToPrivateChannel(_channelName!);
    _wsSub = sub.events.listen((event) {
      final name = event.event.startsWith('.')
          ? event.event.substring(1)
          : event.event;
      if (name != 'notification.created') return;
      _handleRealtimeEvent(event.data);
    });
  }

  void _handleRealtimeEvent(Map<String, dynamic> payload) {
    final rawNotification = payload['notification'];
    final unreadCount = (payload['unread_count'] as num?)?.toInt();

    if (rawNotification is Map<String, dynamic>) {
      final notification = AppNotification.fromJson(rawNotification);
      if (notification.type == NotificationType.groupChatMessage) return;
      emit(state.copyWith(
        notifications: [notification, ...state.notifications],
        unreadCount: unreadCount ?? state.unreadCount,
      ));
      return;
    }
    if (unreadCount != null) {
      emit(state.copyWith(unreadCount: unreadCount));
    }
  }

  @override
  Future<void> close() {
    _wsSub?.cancel();
    if (_channelName != null) {
      WebSocketService.instance.unsubscribe(_channelName!);
    }
    return super.close();
  }
}