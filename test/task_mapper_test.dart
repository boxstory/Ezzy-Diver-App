import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/models/task_mapper.dart';

void main() {
  group('mapTaskStatus', () {
    test('out_for_delivery -> inProgress',
        () => expect(mapTaskStatus('out_for_delivery'), OrderStatus.inProgress));
    test('picked_up -> inProgress',
        () => expect(mapTaskStatus('picked_up'), OrderStatus.inProgress));
    test('delivered -> delivered',
        () => expect(mapTaskStatus('delivered'), OrderStatus.delivered));
    test('rejected -> failed',
        () => expect(mapTaskStatus('rejected'), OrderStatus.failed));
    test('non_reachable -> failed',
        () => expect(mapTaskStatus('non_reachable'), OrderStatus.failed));
    test('assigned -> pending',
        () => expect(mapTaskStatus('assigned'), OrderStatus.pending));
  });

  group('taskToOrder', () {
    test('full list task maps fields including COD', () {
      final o = taskToOrder({
        'id': 7,
        'customer_name': 'A',
        'customer_phone': '+974',
        'customer_address': 'Doha',
        'dl_task_status': 'assigned',
        'cod_amount': 120,
        'dl_task_date': '2026-12-19',
      });
      expect(o.id, '7');
      expect(o.recipientName, 'A');
      expect(o.recipientPhone, '+974');
      expect(o.address, 'Doha');
      expect(o.status, OrderStatus.pending);
      expect(o.codAmount, 120);
    });

    test('minimal/null task does not throw and defaults safely', () {
      final o = taskToOrder({'id': 8, 'dl_task_status': 'picked_up'});
      expect(o.id, '8');
      expect(o.status, OrderStatus.inProgress);
      expect(o.codAmount, isNull);
      expect(o.recipientName, '');
      expect(o.address, '');
    });
  });

  test('Order round-trips codAmount and paymentMethod', () {
    final o = taskToOrder({'id': 9, 'dl_task_status': 'delivered', 'cod_amount': 50, 'payment_method': 'cash'});
    final back = Order.fromJson(o.toJson());
    expect(back.codAmount, 50);
    expect(back.paymentMethod, 'cash');
  });
}
