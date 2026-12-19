import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/api_service.dart';

void main() {
  test('postpone keeps the chosen calendar day', () async {
    final api = MockApiService();
    final o = await api.postponeOrder('ORD-001', DateTime(2025, 1, 5), '10:00 AM');
    expect(o.deliveryWindow, startsWith('Sunday, Jan 5, 2025'));
    expect(o.status, OrderStatus.postponed);
  });

  test('restarting a postponed order keeps its data', () async {
    final api = MockApiService();
    final o = await api.updateOrderStatus('ORD-005', OrderStatus.inProgress);
    expect(o.proofOfDelivery, isNotNull);
  });

  test('bad login throws', () async {
    expect(() => MockApiService().login('x@y.com', 'nope'), throwsException);
  });
}
