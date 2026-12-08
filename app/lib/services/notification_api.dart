import '../models/notification_model.dart';
import 'api_client.dart';

class NotificationList {
  const NotificationList({required this.items, required this.unreadCount});
  final List<AppNotification> items;
  final int unreadCount;
}

class NotificationApi {
  NotificationApi._();
  static final NotificationApi instance = NotificationApi._();

  final ApiClient _api = ApiClient();

  Future<NotificationList> listMine() async {
    final json = await _api.get('/me/notifications');
    final rows = (json['notifications'] as List).cast<Map<String, dynamic>>();
    return NotificationList(
      items: rows.map(AppNotification.fromApi).toList(),
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
    );
  }

  Future<void> markRead(String id) async {
    await _api.patch('/me/notifications/$id/read');
  }

  Future<void> markAllRead() async {
    await _api.patch('/me/notifications/read-all');
  }

  Future<bool> getInAppEnabled() async {
    final json = await _api.get('/me/notifications/preferences');
    return json['inAppNotificationsEnabled'] as bool? ?? true;
  }

  Future<bool> setInAppEnabled(bool enabled) async {
    final json = await _api.put(
      '/me/notifications/preferences',
      body: {'inAppNotificationsEnabled': enabled},
    );
    return json['inAppNotificationsEnabled'] as bool? ?? enabled;
  }
}
