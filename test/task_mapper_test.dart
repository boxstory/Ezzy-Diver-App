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

    test('detail-serializer shape reads customer fields nested under order', () {
      // Mutating endpoints (status/complete) and the task-detail endpoint
      // return DeliveryTaskSerializer, where customer_name/customer_address/
      // customer_phone/cod_amount live under a nested `order` object, not at
      // the top level. The Order must still come out fully populated.
      final o = taskToOrder({
        'id': 7,
        'dl_task_status': 'out_for_delivery',
        'order': {
          'customer_name': 'Alya',
          'customer_phone': '+97455',
          'customer_address': 'West Bay, Doha',
          'cod_amount': 120,
          'payment_method': 'cash',
        },
      });
      expect(o.id, '7');
      expect(o.status, OrderStatus.inProgress);
      expect(o.recipientName, 'Alya');
      expect(o.recipientPhone, '+97455');
      expect(o.address, 'West Bay, Doha');
      expect(o.codAmount, 120);
      expect(o.paymentMethod, 'cash');
    });

    test('top-level customer fields win over nested order fields', () {
      // The list serializer flattens customer_* to the top level. When both
      // are present (defensive), the top-level flat value is authoritative.
      final o = taskToOrder({
        'id': 7,
        'customer_name': 'Flat',
        'customer_address': 'Flat Addr',
        'cod_amount': 50,
        'dl_task_status': 'assigned',
        'order': {
          'customer_name': 'Nested',
          'customer_address': 'Nested Addr',
          'cod_amount': 999,
        },
      });
      expect(o.recipientName, 'Flat');
      expect(o.address, 'Flat Addr');
      expect(o.codAmount, 50);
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
