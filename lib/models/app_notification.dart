import 'json_utils.dart';

/// An in-app notification from `GET driver/notifications/`.
class AppNotification {
  final int id;
  final String title;
  final String message;
  final String type;
  final int? relatedTaskId;
  final bool isRead;
  final DateTime? createdAt;
  final DateTime? readAt;

  const AppNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.type,
    this.relatedTaskId,
    this.isRead = false,
    this.createdAt,
    this.readAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: jint(j['id']),
        title: jstr(j['title'], 'Notification'),
        message: jstr(j['message']),
        type: jstr(j['notification_type'], 'system'),
        relatedTaskId: jintOrNull(j['related_task_id']),
        isRead: jbool(j['is_read']),
        createdAt: jdate(j['created_at']),
        readAt: jdate(j['read_at']),
      );

  AppNotification copyWith({bool? isRead, DateTime? readAt}) => AppNotification(
        id: id,
        title: title,
        message: message,
        type: type,
        relatedTaskId: relatedTaskId,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
        readAt: readAt ?? this.readAt,
      );
}

/// The notifications feed: items + server unread count.
class NotificationsPage {
  final List<AppNotification> items;
  final int unreadCount;
  const NotificationsPage(this.items, {this.unreadCount = 0});

  factory NotificationsPage.fromJson(Map<String, dynamic> j) => NotificationsPage(
        jlist(j['notifications'])
            .map((e) => AppNotification.fromJson(jmap(e)))
            .toList(),
        unreadCount: jint(j['unread_count']),
      );
}
