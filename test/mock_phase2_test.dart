import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';

void main() {
  final api = MockApiService();

  test('mock earnings summary returns populated demo stats', () async {
    final s = await api.getEarningsSummary(period: 'week');
    expect(s.codInHand, isNotEmpty);
    expect(s.totalLifetimeEarnings, isNotEmpty);
    expect(s.period, 'week');
    expect(s.totalDeliveries, greaterThan(0));
  });

  test('mock transactions and settlements are non-empty', () async {
    expect((await api.getTransactions()), isNotEmpty);
    expect((await api.getSettlements()), isNotEmpty);
  });

  test('mock notifications feed has items and an unread count', () async {
    final page = await api.getNotifications();
    expect(page.items, isNotEmpty);
    expect(page.unreadCount, greaterThan(0));
    final marked = await api.markNotificationsRead();
    expect(marked, greaterThan(0));
    expect((await api.getNotifications()).unreadCount, 0); // all cleared
  });

  test('mock profile + setAvailability', () async {
    final p = await api.getProfile();
    expect(p.name, isNotEmpty);
    final updated = await api.setAvailability('on_break');
    expect(updated.availability, 'on_break');
  });

  test('mock addVehicle appends a vehicle that getProfile then reflects', () async {
    final local = MockApiService();
    final before = (await local.getProfile()).vehicles.length;
    final v = await local.addVehicle(
      vehicleType: 'Car', vehicleNo: 'QA-777', vehicleModel: 'Civic', vehicleColor: 'Blue');
    expect(v.id, greaterThan(0));
    expect(v.vehicleType, 'Car');
    final after = await local.getProfile();
    expect(after.vehicles.length, before + 1);
    expect(after.vehicles.any((x) => x.vehicleNo == 'QA-777'), isTrue);
  });

  test('mock updateVehicle changes the matching vehicle in place', () async {
    final local = MockApiService();
    final existing = (await local.getProfile()).vehicles.first;
    final updated = await local.updateVehicle(existing.id,
        vehicleColor: 'Black', vehicleStatus: 'inactive');
    expect(updated.vehicleColor, 'Black');
    expect(updated.vehicleStatus, 'inactive');
    final reread = (await local.getProfile())
        .vehicles
        .firstWhere((x) => x.id == existing.id);
    expect(reread.vehicleColor, 'Black');
    expect(reread.vehicleStatus, 'inactive');
  });
}
