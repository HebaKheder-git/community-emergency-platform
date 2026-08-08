import 'package:equatable/equatable.dart';
import '../../models/app_notification.dart';

enum NotificationListStatus { idle, loading, loadingMore, loaded, failure }
enum UnreadCountStatus { idle, loading, loaded, failure }

class NotificationState extends Equatable {
  final NotificationListStatus listStatus;
  final List<AppNotification> notifications;
  final int currentPage;
  final int lastPage;
  final String? errorMessage;

  final UnreadCountStatus unreadCountStatus;
  final int unreadCount;

  const NotificationState({
    this.listStatus = NotificationListStatus.idle,
    this.notifications = const [],
    this.currentPage = 1,
    this.lastPage = 1,
    this.errorMessage,
    this.unreadCountStatus = UnreadCountStatus.idle,
    this.unreadCount = 0,
  });

  bool get hasMore => currentPage < lastPage;

  /// What the bell badge should literally show — '' hides it, otherwise
  /// the number, or '5+' once it passes 5.
  String get badgeLabel {
    if (unreadCount <= 0) return '';
    if (unreadCount > 5) return '5+';
    return '$unreadCount';
  }

  NotificationState copyWith({
    NotificationListStatus? listStatus,
    List<AppNotification>? notifications,
    int? currentPage,
    int? lastPage,
    String? errorMessage,
    UnreadCountStatus? unreadCountStatus,
    int? unreadCount,
  }) {
    return NotificationState(
      listStatus: listStatus ?? this.listStatus,
      notifications: notifications ?? this.notifications,
      currentPage: currentPage ?? this.currentPage,
      lastPage: lastPage ?? this.lastPage,
      errorMessage: errorMessage,
      unreadCountStatus: unreadCountStatus ?? this.unreadCountStatus,
      unreadCount: unreadCount ?? this.unreadCount,
    );
  }

  @override
  List<Object?> get props => [
        listStatus,
        notifications,
        currentPage,
        lastPage,
        errorMessage,
        unreadCountStatus,
        unreadCount,
      ];
}