import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/services/secure_cache.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';

/// Two drivers on one phone: work not sent yet stays with the driver who did it.
Order _order(String id, {OrderStatus status = OrderStatus.inProgress}) => Order(
      id: id,
      recipientName: 'Alya',
      address: 'Doha',
      city: 'Doha',
      zipCode: '1',
      deliveryWindow: const TimeWindow(),
      pickupAddress: 'Hub',
      pickupCity: 'Doha',
      pickupZipCode: '1',
      pickupWindow: const TimeWindow(),
      status: status,
      items: const [],
    );

class _Api extends MockApiService {
  bool online = true;
  final sent = <String>[];
  @override
  Future<OrdersPage> getOrders({DateTime? from, DateTime? to, String? cursor, int limit = 50}) async =>
      OrdersPage([_order('ORD-1'), _order('ORD-2')]);
  @override
  Future<Order> addFailureReason(String orderId, String reason,
      {String? reasonCode, String? photoPath, double? lat, double? lng}) async {
    if (!online) throw const ApiException(ApiErrorKind.network, '');
    if (photoPath != null) File(photoPath).readAsStringSync();
    sent.add('$orderId:$reason');
    return _order(orderId, status: OrderStatus.failed);
  }
}

class _Store extends SecureCache {
  final values = <String, String>{};
  bool locked = false;
  @override
  Future<String?> read(String key) async => locked ? throw const SecureCacheLocked() : values[key];
  @override
  Future<bool> write(String key, String v) async {
    if (locked) return false;
    values[key] = v;
    return true;
  }
}

void main() {
  late Directory dir;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('ezzy');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  OrdersProvider open(_Api api, [SecureCache? store]) =>
      OrdersProvider(api, OfflineQueue(folder: () async => dir, cache: store));

  test('unsent work survives another driver and is sent only by its own driver', () async {
    final api = _Api();
    final photo = File('${dir.path}/camera.jpg')..writeAsStringSync('photo');
    final p = open(api);
    await p.claim('A');
    await p.fetch();
    api.online = false;
    await p.fail('ORD-1', 'by A', photoPath: photo.path);
    photo.deleteSync();

    // A is signed out for being idle; B signs in on the same phone.
    api.online = true;
    final said = p.messages.first;
    await p.claim('B');
    expect(p.orders, isEmpty);
    expect(p.pendingCount, 0);
    expect(await said, contains('1 unsent change'));
    await p.fetch();
    await p.fail('ORD-2', 'by B');
    expect(api.sent, ['ORD-2:by B']);

    await p.claim('A');
    expect(p.pendingCount, 1);
    await p.fetch();
    expect(api.sent, ['ORD-2:by B', 'ORD-1:by A']);
    expect(p.pendingCount, 0);
  });

  test('it also survives closing the app in between', () async {
    final api = _Api()..online = false;
    final a = open(api);
    await a.claim('A');
    await a.fetch();
    await a.fail('ORD-1', 'by A');
    final b = open(api);
    await b.claim('B');
    api.online = true;
    await b.fetch();
    expect(api.sent, isEmpty);
    final again = open(api);
    await again.claim('A');
    await again.fetch();
    expect(api.sent, ['ORD-1:by A']);
  });

  test('after a restart the driver still sees which orders are not sent', () async {
    final api = _Api()..online = false;
    final a = open(api);
    await a.claim('A');
    await a.fetch();
    await a.fail('ORD-1', 'by A');
    final again = open(api);
    await pumpEventQueue(); // The saved orders are on show before the sign-in is known.
    expect(again.orders, isNotEmpty);
    await again.claim('A');
    expect([for (final o in again.orders) if (o.pendingSync) o.id], ['ORD-1']);
    expect(again.pendingCount, 1);
  });

  test('logging out drops only the work of the driver who logs out', () async {
    final api = _Api()..online = false;
    final p = open(api);
    await p.claim('A');
    await p.fetch();
    await p.fail('ORD-1', 'by A');
    await p.claim('B');
    await p.fetch();
    await p.fail('ORD-2', 'by B');
    await p.reset();
    await p.claim('A');
    expect(p.pendingCount, 1);
    api.online = true;
    await p.fetch();
    expect(api.sent, ['ORD-1:by A']);
  });

  test('work queued by the version before this one belongs to the driver who was signed in', () async {
    await OfflineQueue(folder: () async => dir).add('ORD-1', 'fail', {'reason': 'old'});
    SharedPreferences.setMockInitialValues({
      'ezzy_orders_owner': 'A',
      'ezzy_pending_actions':
          (await SharedPreferences.getInstance()).getString('ezzy_pending_actions')!,
    });
    final api = _Api();
    final p = open(api);
    await p.claim('B');
    await p.fetch();
    expect(api.sent, isEmpty);
    await p.claim('A');
    await p.fetch();
    expect(api.sent, ['ORD-1:old']);
  });

  test('old work read late from a locked store is still not given to the next driver', () async {
    final store = _Store();
    await OfflineQueue(cache: store).add('ORD-1', 'fail', {'reason': 'old'});
    SharedPreferences.setMockInitialValues({'ezzy_orders_owner': 'A'});
    final api = _Api();
    store.locked = true;
    final p = open(api, store);
    await p.claim('B');
    store.locked = false;
    await p.fetch();
    expect(api.sent, isEmpty);
    await p.claim('C');
    await p.fetch();
    expect(api.sent, isEmpty);
    await p.claim('A');
    await p.fetch();
    expect(api.sent, ['ORD-1:old']);
  });
}
