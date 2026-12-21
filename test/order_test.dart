import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';

void main() {
  test('postpone stores the exact chosen local date and time', () async {
    final api = MockApiService();
    final when = DateTime(2030, 1, 5, 10, 30);
    final o = await api.postponeOrder('ORD-001', when);
    expect(o.deliveryWindow.start, when);
    expect(o.status, OrderStatus.postponed);
  });

  test('changing status keeps proof data', () async {
    final api = MockApiService();
    final o = await api.updateOrderStatus('ORD-005', OrderStatus.inProgress);
    expect(o.proofOfDelivery, isNotNull);
  });

  test('bad login throws an unauthorized ApiException', () async {
    expect(
      () => MockApiService().login('x@y.com', 'nope'),
      throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.unauthorized)),
    );
  });

  test('login returns a session with a token', () async {
    final s = await MockApiService().login('driver@3pl.com', 'password123');
    expect(s.accessToken, isNotEmpty);
    expect(s.user.email, 'driver@3pl.com');
  });

  test('Order JSON round-trip loses nothing', () async {
    final page = await MockApiService().getOrders();
    for (final o in page.orders) {
      final back = Order.fromJson(o.toJson());
      expect(back.toJson(), o.toJson());
    }
  });

  test('Order.fromJson reads the documented API format', () {
    final o = Order.fromJson({
      'id': 'X1',
      'recipient': {'name': 'A', 'phone': '+1'},
      'dropoff': {'address': 'a', 'city': 'c', 'zip': 'z', 'location': {'lat': 1, 'lng': 2},
                  'window': {'start': '2030-01-01T10:00:00Z'}},
      'pickup': {'address': 'p', 'city': 'pc', 'zip': 'pz'},
      'status': 'in_progress',
      'items': [{'name': 'box', 'quantity': 2}],
    });
    expect(o.status, OrderStatus.inProgress);
    expect(o.location?.lat, 1.0);
    expect(o.itemCount, 2);
    expect(o.deliveryWindow.start, DateTime.utc(2030, 1, 1, 10));
  });

  test('location pings reach the API', () async {
    final api = MockApiService();
    await api.sendLocation(LocationPing(1, 2, 5, DateTime.utc(2030)));
    expect(api.pings.single.toJson()['lat'], 1.0);
  });

  test('proof with received-by and code marks delivered', () async {
    final o = await MockApiService().addProofOfDelivery('ORD-003', File('p.jpg'), receivedBy: 'Neighbour', otp: '1234');
    expect(o.status, OrderStatus.delivered);
  });

  test('unknown order gives notFound', () async {
    expect(
      () => MockApiService().addProofOfDelivery('NOPE', File('x.jpg')),
      throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.notFound)),
    );
  });

  test('Collect.fromJson reads decimal strings and survives round-trip', () {
    final c = Collect.fromJson({'amount': '250.00', 'cod': '250.00', 'fee': '0.00', 'currency': 'QAR'})!;
    expect(c.amount, '250.00');
    expect(c.cod, '250.00');
    expect(c.fee, '0.00');
    expect(c.currency, 'QAR');
    expect(Collect.fromJson(c.toJson())!.fee, '0.00');
  });

  test('Order round-trips collect/refund/note losslessly', () {
    final o = Order.fromJson({
      'id': 'X1',
      'recipient': {'name': 'A', 'phone': '+1'},
      'dropoff': {'address': 'a', 'city': 'c', 'zip': 'z', 'window': {'label': null}},
      'pickup': {'address': 'p', 'city': 'pc', 'zip': 'pz'},
      'status': 'pending',
      'items': const [],
      'collect': {'amount': '250.00', 'cod': '250.00', 'fee': '0.00', 'currency': 'QAR'},
      'refund': {'amount': '120.00', 'currency': 'QAR'},
      'note': 'Call before arriving',
    });
    final back = Order.fromJson(o.toJson());
    expect(back.collect!.amount, '250.00');
    expect(back.refund!.amount, '120.00');
    expect(back.note, 'Call before arriving');
  });

  test('Collect handles odd money strings and null without crashing', () {
    expect(Collect.fromJson({'amount': '250', 'cod': '', 'fee': 'x', 'currency': 'QAR'})!.amount, '250');
    expect(Collect.fromJson(null), isNull);
    expect(Refund.fromJson(null), isNull);
  });
}
