import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/driver_profile.dart';
import 'package:ezzy_delivery/models/driver_stats.dart';
import 'package:ezzy_delivery/models/app_notification.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/state/home_provider.dart';
import 'package:ezzy_delivery/state/earnings_provider.dart';
import 'package:ezzy_delivery/state/notifications_provider.dart';
import 'package:ezzy_delivery/state/profile_provider.dart';

// A mock whose chosen call blows up, to drive the error path.
class _BoomApi extends MockApiService {
  _BoomApi(this.where);
  final String where;
  static const _e = ApiException(ApiErrorKind.server, 'boom');
  @override
  Future<DriverStats> getEarningsSummary({String period = 'month'}) async =>
      where == 'earnings' ? throw _e : super.getEarningsSummary(period: period);
  @override
  Future<NotificationsPage> getNotifications({bool unreadOnly = false}) async =>
      where == 'notif' ? throw _e : super.getNotifications(unreadOnly: unreadOnly);
  @override
  Future<DriverProfile> getProfile() async =>
      where == 'profile' ? throw _e : super.getProfile();
}

void main() {
  test('HomeProvider.load populates stats + recent and toggles isLoading', () async {
    final p = HomeProvider(MockApiService());
    expect(p.isLoading, isFalse);
    final f = p.load();
    expect(p.isLoading, isTrue);
    await f;
    expect(p.isLoading, isFalse);
    expect(p.stats, isNotNull);
    expect(p.recent, isNotEmpty);
    expect(p.error, isNull);
  });

  test('HomeProvider surfaces errors', () async {
    final p = HomeProvider(_BoomApi('earnings'));
    await p.load();
    expect(p.error, isNotNull);
    expect(p.isLoading, isFalse);
  });

  test('EarningsProvider.load + setPeriod reloads with new period', () async {
    final p = EarningsProvider(MockApiService());
    await p.load();
    expect(p.stats, isNotNull);
    expect(p.transactions, isNotEmpty);
    expect(p.settlements, isNotEmpty);
    await p.setPeriod('week');
    expect(p.period, 'week');
    expect(p.stats!.period, 'week');
  });

  test('NotificationsProvider load + markAllRead + markRead', () async {
    final p = NotificationsProvider(MockApiService());
    await p.load();
    expect(p.items, isNotEmpty);
    expect(p.unreadCount, greaterThan(0));
    final firstUnread = p.items.firstWhere((n) => !n.isRead);
    await p.markRead(firstUnread.id);
    expect(p.items.firstWhere((n) => n.id == firstUnread.id).isRead, isTrue);
    await p.markAllRead();
    expect(p.unreadCount, 0);
    expect(p.items.every((n) => n.isRead), isTrue);
  });

  test('NotificationsProvider surfaces errors', () async {
    final p = NotificationsProvider(_BoomApi('notif'));
    await p.load();
    expect(p.error, isNotNull);
  });

  test('ProfileProvider.load + setAvailability', () async {
    final p = ProfileProvider(MockApiService());
    await p.load();
    expect(p.profile, isNotNull);
    await p.setAvailability('on_break');
    expect(p.profile!.availability, 'on_break');
  });

  test('ProfileProvider surfaces errors', () async {
    final p = ProfileProvider(_BoomApi('profile'));
    await p.load();
    expect(p.error, isNotNull);
  });

  test('ProfileProvider.uploadAvatar updates the profile photo', () async {
    final p = ProfileProvider(MockApiService());
    await p.load();
    expect(p.profile!.photoUrl, isNull);
    final ok = await p.uploadAvatar('/tmp/selfie.jpg');
    expect(ok, isTrue);
    expect(p.profile!.photoUrl, contains('selfie.jpg'));
    expect(p.savingAvatar, isFalse);
  });
}
