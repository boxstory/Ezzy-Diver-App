import 'package:flutter/foundation.dart';
import '../models/app_notification.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';

/// Backs the Notifications screen and the header bell's unread badge.
class NotificationsProvider extends ChangeNotifier {
  NotificationsProvider(this._api);
  final ApiService _api;

  List<AppNotification> items = const [];
  int unreadCount = 0;
  bool unreadOnly = false;
  bool isLoading = false;
  String? error;

  /// Forgets the signed-out driver. Does not notify: called before the next screen is built.
  void reset() {
    items = const [];
    unreadCount = 0;
    error = null;
  }

  Future<void> setUnreadOnly(bool v) async {
    if (v == unreadOnly) return;
    unreadOnly = v;
    await load();
  }

  Future<void> load() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final page = await _api.getNotifications(unreadOnly: unreadOnly);
      items = page.items;
      unreadCount = page.unreadCount;
    } on ApiException catch (e) {
      error = e.userMessage;
    } catch (_) {
      error = 'Could not load notifications.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Marks one notification read optimistically, then tells the server.
  Future<void> markRead(int id) async {
    final i = items.indexWhere((n) => n.id == id);
    if (i == -1 || items[i].isRead) return;
    items = List.of(items)..[i] = items[i].copyWith(isRead: true, readAt: DateTime.now());
    if (unreadCount > 0) unreadCount--;
    notifyListeners();
    try {
      await _api.markNotificationsRead(ids: [id]);
    } on ApiException {
      // Leave the optimistic state; a refresh will reconcile.
    }
  }

  Future<void> markAllRead() async {
    items = items.map((n) => n.isRead ? n : n.copyWith(isRead: true, readAt: DateTime.now())).toList();
    unreadCount = 0;
    notifyListeners();
    try {
      await _api.markNotificationsRead();
    } on ApiException {
      // Reconciled on next refresh.
    }
  }
}
