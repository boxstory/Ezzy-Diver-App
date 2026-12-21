import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';

class _OfflineApi extends MockApiService {
  @override
  Future<Order> editOrderLocation(String orderId,
          {double? lat, double? lng, String? zone, String? street, String? building, String? unit}) async =>
      throw const ApiException(ApiErrorKind.network, 'offline');
}

class _SpyApi extends MockApiService {
  Map<String, Object?>? call;
  @override
  Future<Order> editOrderLocation(String orderId,
      {double? lat, double? lng, String? zone, String? street, String? building, String? unit}) {
    call = {'id': orderId, 'lat': lat, 'lng': lng, 'zone': zone, 'street': street, 'building': building, 'unit': unit};
    return super.editOrderLocation(orderId, zone: zone);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('MockApiService.editOrderLocation flips precision to by_driver', () async {
    final api = MockApiService();
    final id = (await api.getOrders()).orders.first.id;
    final o = await api.editOrderLocation(id, zone: '74', building: '43');
    expect(o.dropoffPlace!.precision, 'by_driver');
    expect(o.dropoffPlace!.zone, '74');
    expect(o.dropoffPlace!.building, '43');
  });

  test('OrdersProvider.editLocation offline queues exactly one edit_location action', () async {
    final queue = OfflineQueue();
    final p = OrdersProvider(_OfflineApi(), queue);
    await p.fetch();
    final id = p.orders.first.id;
    final before = p.pendingCount;
    await p.editLocation(id, zone: '74', building: '43');
    final items = await queue.items();
    expect(items.where((a) => a.type == 'edit_location'), hasLength(1));
    expect(p.pendingCount, before + 1);
    expect(p.orders.firstWhere((o) => o.id == id).dropoffPlace!.precision, 'by_driver');
  });

  test('PendingAction edit_location dispatches to editOrderLocation', () async {
    final api = _SpyApi();
    final id = (await api.getOrders()).orders.first.id;
    await PendingAction('a1', id, 'edit_location',
        {'lat': 25.3, 'lng': 51.5, 'zone': '74', 'street': '5', 'building': '43', 'unit': null},
        DateTime.now()).run(api);
    expect(api.call, {'id': id, 'lat': 25.3, 'lng': 51.5, 'zone': '74', 'street': '5', 'building': '43', 'unit': null});
  });
}
