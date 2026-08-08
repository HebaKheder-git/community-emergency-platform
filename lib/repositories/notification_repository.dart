import '../core/api_client.dart';
import '../models/app_notification.dart';

class NotificationRepository {
  NotificationRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  Future<int> getUnreadCount() async {
    final json = await _apiClient.get('/user-notifications/unread-count');
    return (json['unread_count'] as num?)?.toInt() ?? 0;
  }

  Future<NotificationPage> getNotifications({
    int page = 1,
    int perPage = 15,
  }) async {
    final json = await _apiClient
        .get('/user-notifications?page=$page&per_page=$perPage');
    return NotificationPage.fromJson(json);
  }

  /// Returns the `navigation` payload the backend sends back on read, so
  /// the caller can route immediately instead of re-parsing the list item.
  Future<NotificationNavigation?> markAsRead(int id) async {
    final json = await _apiClient.patch('/user-notifications/$id/read');
    final nav = json['navigation'];
    return nav != null
        ? NotificationNavigation.fromJson(nav as Map<String, dynamic>)
        : null;
  }
}