import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/cod_pending.dart';
import 'package:ezzy_delivery/models/cod_submit_result.dart';

const _totals = {'fawran': '200.00', 'link': '0.00', 'card': '20.00', 'bank': '0.00', 'atm': '0.00'};

Map<String, dynamic> _pendingJson() => {
      'count': 1,
      'total_pending_cod': '100.00',
      'tasks': [
        {
          'task_id': 7, 'task_number': 'T7', 'cod_collected_amount': '120.00',
          'payment_method': 'split', 'cash_amount': '100.00',
          'legs': [
            {'method': 'pos', 'amount': '20.00', 'reference': 'R1'},
          ],
        },
      ],
      'electronic_items': [
        {
          'task_id': 11, 'task_number': 'T11', 'order_number': 'ORD-011',
          'customer_name': 'Layla', 'collected_at': '2026-12-20T10:00:00Z',
          'legs': [
            {'method': 'fawran', 'amount': '200.00', 'reference': ''},
          ],
        },
        {
          'task_id': null, 'task_number': null, 'order_number': null,
          'customer_name': null, 'collected_at': '2026-12-20T11:00:00Z',
          'legs': [
            {'method': 'pos', 'amount': '20.00', 'reference': ''},
          ],
        },
      ],
      'electronic_totals': _totals,
    };

void main() {
  test('CodPending parses the cash and electronic parts', () {
    final p = CodPending.fromJson(_pendingJson());
    final task = p.tasks.single;
    expect(task.cashAmount, '100.00');
    expect(task.paymentMethod, 'split');
    expect(task.codCollectedAmount, '120.00');
    expect(task.legs.single.method, 'pos');
    expect(task.legs.single.amount, '20.00');
    expect(task.legs.single.reference, 'R1');

    final item = p.electronicItems.first;
    expect(item.taskId, 11);
    expect(item.taskNumber, 'T11');
    expect(item.orderNumber, 'ORD-011');
    expect(item.customerName, 'Layla');
    expect(item.collectedAt, DateTime.utc(2026, 12, 20, 10));
    expect(item.legs.single.amount, '200.00');

    final standalone = p.electronicItems[1];
    expect(standalone.taskId, isNull);
    expect(standalone.taskNumber, isNull);
    expect(standalone.orderNumber, isNull);
    expect(standalone.customerName, isNull);

    expect(p.electronicTotals, _totals);
  });

  test('an older backend sends none of the new fields', () {
    final p = CodPending.fromJson({
      'count': 1,
      'total_pending_cod': '50.00',
      'tasks': [
        {'task_id': 1, 'task_number': 'T1', 'cod_collected_amount': '50.00'},
      ],
    });
    expect(p.tasks.single.cashAmount, isNull);
    expect(p.tasks.single.paymentMethod, isNull);
    expect(p.tasks.single.legs, isEmpty);
    expect(p.electronicItems, isEmpty);
    expect(p.electronicTotals, isEmpty);
  });

  test('malformed entries are skipped, never thrown', () {
    final p = CodPending.fromJson({
      'tasks': [
        'junk',
        {
          'task_id': 1, 'task_number': 'T1', 'cash_amount': 'abc',
          'legs': [
            'junk',
            {'amount': '5.00'},
            {'method': '', 'amount': '5.00'},
            {'method': 'fawran'},
            {'method': 'fawran', 'amount': 'x'},
            {'method': 'link', 'amount': '5.00'},
          ],
        },
        {'task_id': 2, 'task_number': 'T2', 'cash_amount': '  ', 'legs': 'junk'},
      ],
      'electronic_items': [
        null,
        3,
        {'task_id': 4, 'legs': []},
        {'task_id': 5, 'legs': 'junk'},
      ],
      'electronic_totals': {'fawran': '5.00', 'link': null, 'card': 'x', 'bank': {}},
    });
    expect(p.tasks.length, 2);
    expect(p.tasks[0].cashAmount, isNull);
    expect(p.tasks[0].legs.map((l) => l.method), ['link']);
    expect(p.tasks[0].legs.single.reference, '');
    expect(p.tasks[1].cashAmount, isNull);
    expect(p.tasks[1].legs, isEmpty);
    expect(p.electronicItems, isEmpty);
    expect(p.electronicTotals, {'fawran': '5.00'});

    final odd = CodPending.fromJson({'electronic_items': 'junk', 'electronic_totals': []});
    expect(odd.electronicItems, isEmpty);
    expect(odd.electronicTotals, isEmpty);
  });

  test('withAmount and cashOnly keep the new fields', () {
    final p = CodPending.fromJson(_pendingJson());
    final cash = p.cashOnly({7: '100.00'});
    expect(cash.electronicItems.length, 2);
    expect(cash.electronicTotals, _totals);
    final task = cash.tasks.single;
    expect(task.codCollectedAmount, '100.00');
    expect(task.cashAmount, '100.00');
    expect(task.paymentMethod, 'split');
    expect(task.legs.single.method, 'pos');
  });

  test('needs_handin is a bool or nothing, and survives withAmount', () {
    CodPendingTask task(Object? v) =>
        CodPendingTask.fromJson({'task_id': 1, 'needs_handin': v});
    expect(task(true).needsHandin, isTrue);
    expect(task(false).needsHandin, isFalse);
    for (final v in [null, 'true', 1]) {
      expect(task(v).needsHandin, isNull);
    }
    expect(task(true).withAmount('0.00').needsHandin, isTrue);
  });

  test('a submit result carries the cash and electronic parts', () {
    final single = CodSubmitResult.single({
      'cod_amount': '500.00',
      'cash_submitted': '300.00',
      'legs': [
        {'method': 'fawran', 'amount': '200.00', 'reference': ''},
      ],
      'electronic_totals': _totals,
    });
    expect(single.cashSubmitted, '300.00');
    expect(single.legs.single.method, 'fawran');
    expect(single.electronicTotals, _totals);

    final bulk = CodSubmitResult.bulk({'cash_submitted': '40.00', 'electronic_totals': _totals});
    expect(bulk.cashSubmitted, '40.00');
    expect(bulk.legs, isEmpty);
    expect(bulk.electronicTotals, _totals);
  });

  test('a submit result from an older backend has no cash figure', () {
    for (final r in [CodSubmitResult.single({}), CodSubmitResult.bulk({})]) {
      expect(r.cashSubmitted, isNull);
      expect(r.legs, isEmpty);
      expect(r.electronicTotals, isEmpty);
    }
  });

  test('CodSubmitResult.confirm maps the confirm response', () {
    final r = CodSubmitResult.confirm({
      'transaction_code': 'TXN-C',
      'cash_submitted': '0.00',
      'electronic_totals': _totals,
      'electronic_items': [],
      'submitted_at': '2026-12-20T12:00:00Z',
    });
    expect(r.transactionCode, 'TXN-C');
    expect(r.cashSubmitted, '0.00');
    expect(r.electronicTotals, _totals);
    expect(r.legs, isEmpty);
    expect(r.tasksSettled, 0);
    expect(r.submittedAt, DateTime.utc(2026, 12, 20, 12));
  });
}
