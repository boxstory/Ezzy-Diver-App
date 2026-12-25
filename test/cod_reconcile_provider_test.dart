import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/cod_pending.dart';
import 'package:ezzy_delivery/models/cod_submit_result.dart';
import 'package:ezzy_delivery/models/json_utils.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/state/cod_reconcile_provider.dart';

import 'cod_office_fake.dart';

const _refused = ApiException(ApiErrorKind.validation, 'Ask the office.', statusCode: 400);
const _noAnswer = ApiException(ApiErrorKind.timeout, '');

/// A list that answers only when told to.
class _SlowOffice extends FakeOffice {
  _SlowOffice(super.pending);
  Completer<void>? gate;
  @override
  Future<CodPending> getPendingCod() async {
    await gate?.future;
    return super.getPendingCod();
  }
}

void main() {
  Future<CodReconcileProvider> loaded(FakeOffice office) async {
    final p = CodReconcileProvider(office);
    await p.load();
    return p;
  }

  test('the new server fields are parsed, kept, and null on an older backend', () {
    final p = CodPending.fromJson({
      'door_refunds': '50.00',
      'tasks': [codTask(1, total: '520.00')],
    });
    expect(p.doorRefunds, '50.00');
    expect(p.tasks.single.collectedTotal, '520.00');
    final cash = p.cashOnly({1: '300.00'});
    expect(cash.doorRefunds, '50.00');
    expect(cash.tasks.single.collectedTotal, '520.00');

    final old = CodPending.fromJson({
      'tasks': [codTask(1, total: null)],
    });
    expect(old.doorRefunds, isNull);
    expect(old.tasks.single.collectedTotal, isNull);
  });

  test('subtractMoney works in whole dirhams', () {
    expect(subtractMoney('0.30', '0.10'), '0.20');
    expect(subtractMoney('300.00', '350.50'), '-50.50');
    expect(subtractMoney('300.00', '-50.00'), '350.00');
  });

  group('amounts', () {
    test('count the cash, not the collected amount', () async {
      final p = await loaded(FakeOffice({
        'tasks': [
          codTask(1, cash: '300.00', legs: {'pos': '200.00'}),
          codTask(2, cash: null, total: null, needsHandin: null, collected: '80.50'),
        ],
      }));
      p.selectAll();
      expect(p.selectedAmount, '380.50');
      expect(p.amountDue, '380.50');
    });

    test('door refunds come off once, and may leave the office owing', () async {
      final p = await loaded(FakeOffice({
        'door_refunds': '350.25',
        'tasks': [codTask(1, cash: '300.00', total: '300.00'), codTask(2)],
      }));
      p.toggle(1);
      expect(p.selectedAmount, '300.00');
      expect(p.amountDue, '-50.25');
      p.toggle(2);
      expect(p.amountDue, '449.75');
    });
  });

  group('submit', () {
    test('reports the cash the server deposited', () async {
      final office = FakeOffice({'tasks': [codTask(1)]},
          result: const CodSubmitResult(tasksSettled: 1, cashSubmitted: '499.00'));
      final p = await loaded(office)
        ..selectAll();
      expect(await p.submitSelected(), isTrue);
      expect(p.submittedAmount, '499.00');
    });

    test('falls back to the amount shown', () async {
      final p = await loaded(FakeOffice({'door_refunds': '50.00', 'tasks': [codTask(1)]}))
        ..selectAll();
      expect(await p.submitSelected(), isTrue);
      expect(p.submittedAmount, '450.00');
    });

    test('sends a split for one order', () async {
      final office = FakeOffice({'tasks': [codTask(1), codTask(2)]});
      final p = await loaded(office)
        ..toggle(1);
      await p.submitSelected(paymentSplit: {'cash': '300.00', 'fawran': '200.00'});
      expect(office.sent.single['split'], {'cash': '300.00', 'fawran': '200.00'});
      expect(p.submittedAmount, '300.00');
    });

    test('never sends a split for several orders', () async {
      final office = FakeOffice({'tasks': [codTask(1), codTask(2)]});
      final p = await loaded(office)
        ..selectAll();
      await p.submitSelected(paymentSplit: {'cash': '300.00', 'fawran': '200.00'});
      expect(office.sent.single, {'many': [1, 2], 'method': 'cash'});
      expect(p.submittedAmount, '1000.00');
    });

    test('is refused while the list is loading', () async {
      final office = _SlowOffice({'tasks': [codTask(1)]});
      final p = await loaded(office)
        ..selectAll();
      office.gate = Completer();
      final reload = p.load();
      expect(p.isBusy, isTrue);
      expect(await p.submitSelected(), isFalse);
      expect(office.sent, isEmpty);
      office.gate!.complete();
      await reload;
      expect(p.isBusy, isFalse);
    });
  });

  group('split', () {
    final mixed = codTask(1, cash: '300.00', legs: {'pos': '200.00'});

    test('replaces the cash, and is sent with the submit', () async {
      final office = FakeOffice({'door_refunds': '10.00', 'tasks': [codTask(1), codTask(2)]});
      final p = await loaded(office)
        ..toggle(1);
      expect(p.setSplit({'cash': '300', 'fawran': '200.0'}), isNull);
      expect(p.split, {'cash': '300.00', 'fawran': '200.00'});
      expect(p.cashOf(p.tasks.first), '300.00');
      expect(p.amountDue, '290.00');
      expect(await p.submitSelected(), isTrue);
      expect(office.sent.single['split'], {'cash': '300.00', 'fawran': '200.00'});
      expect(p.submittedAmount, '290.00');
    });

    test('is refused when it does not fit the order', () async {
      final p = await loaded(FakeOffice({'tasks': [codTask(1)]}))
        ..toggle(1);
      for (final bad in [
        {'cash': '300.00', 'fawran': '199.99'},
        {'cash': '300.00', 'fawran': '200.01'},
        {'cash': '0.00', 'fawran': '500.00'},
        {'fawran': '500.00'},
        {'cash': '500.00', 'fawran': '0'},
        {'cash': '299.999', 'fawran': '200.001'},
        {'cash': '600.00', 'fawran': '-100.00'},
        {'cash': '300,00', 'fawran': '200.00'},
      ]) {
        expect(p.setSplit(bad), isNotNull, reason: '$bad');
        expect(p.split, isNull, reason: '$bad');
      }
    });

    test('equal to the stored one counts as none', () async {
      final p = await loaded(FakeOffice({'tasks': [mixed]}))
        ..toggle(1);
      expect(p.setSplit({'cash': '250.00', 'fawran': '50.00', 'pos': '200.00'}), isNull);
      expect(p.split, isNotNull);
      expect(p.setSplit({'cash': '300.0', 'fawran': '0', 'pos': '200'}), isNull);
      expect(p.split, isNull);
      expect(p.amountDue, '300.00');
    });

    test('is dropped when the selection changes, on undo and on reload', () async {
      final p = await loaded(FakeOffice({'tasks': [codTask(1), codTask(2)]}))
        ..toggle(1);
      final parts = {'cash': '300.00', 'fawran': '200.00'};
      void saved() {
        expect(p.setSplit(parts), isNull);
        expect(p.split, isNotNull);
      }

      saved();
      p.toggle(2);
      expect(p.split, isNull);
      p.toggle(2);
      expect(p.split, isNull);
      saved();
      p.clearSplit();
      expect(p.split, isNull);
      saved();
      await p.load();
      expect(p.split, isNull);
      expect(p.amountDue, '500.00');
    });

    test('is offered only for one order that was not refunded', () async {
      Future<bool> offered(Map<String, dynamic> task) async {
        final p = await loaded(FakeOffice({'tasks': [task]}))
          ..selectAll();
        return p.splitTask != null;
      }

      expect(await offered(codTask(1)), isTrue);
      expect(await offered(codTask(1, collected: '480.00')), isTrue); // 20.00 door fee
      expect(await offered(mixed), isTrue);
      expect(await offered(codTask(1, total: null)), isFalse);
      expect(await offered(codTask(1, cash: '400.00')), isFalse);
      expect(await offered(codTask(1, cash: '250.00', legs: {'pos': '200.00'})), isFalse);
      expect(await offered(codTask(1, cash: '0.00')), isFalse);

      final two = await loaded(FakeOffice({'tasks': [codTask(1), codTask(2)]}));
      expect(two.splitTask, isNull);
      two.selectAll();
      expect(two.splitTask, isNull);
      expect(two.setSplit({'cash': '300.00', 'fawran': '200.00'}), isNotNull);
    });

    test('shows in the electronic payments, without counting the old part twice', () async {
      final p = await loaded(FakeOffice({
        'tasks': [mixed, codTask(2)],
        'electronic_items': [
          codPaid(9, {'fawran': '75.00'}),
          codPaid(1, {'pos': '200.00'}),
        ],
        'electronic_totals': {'fawran': '75.00', 'card': '200.00'},
      }))
        ..toggle(1);
      p.setSplit({'cash': '250.00', 'fawran': '100.00', 'pos': '150.00'});
      expect(p.electronicTotals, {'fawran': '175.00', 'card': '150.00'});
      expect(p.electronicItems, hasLength(2));
      expect({for (final l in p.electronicItems.last.legs) l.method: l.amount},
          {'fawran': '100.00', 'pos': '150.00'});

      p
        ..toggle(1)
        ..toggle(2)
        ..setSplit({'cash': '300.00', 'fawran': '200.00'});
      expect(p.electronicTotals, {'fawran': '275.00', 'card': '200.00'});
      expect(p.electronicItems.map((i) => i.taskId), [9, 1, 2]);
    });

    test('stays after a refusal, so the driver can correct it', () async {
      final p = await loaded(FakeOffice({'tasks': [codTask(1)]}, refusal: _refused))
        ..toggle(1);
      p.setSplit({'cash': '300.00', 'fawran': '200.00'});
      expect(await p.submitSelected(), isFalse);
      expect(p.error, 'Ask the office.');
      expect(p.split, isNotNull);
    });
  });

  group('confirm', () {
    final electronic = {
      'tasks': [],
      'electronic_items': [
        codPaid(9, {'fawran': '75.00'}),
      ],
      'electronic_totals': {'fawran': '75.00'},
    };

    test('is sent only when there is no cash and there is something to confirm', () async {
      for (final pending in [
        {'tasks': []},
        {...electronic, 'tasks': [codTask(1)]},
      ]) {
        final office = FakeOffice(pending);
        final p = await loaded(office);
        expect(p.canConfirm, isFalse);
        expect(await p.confirmElectronic(), isFalse);
        expect(office.sent, isEmpty);
      }
    });

    test('is sent once, and keeps what it closed for the slip', () async {
      final office = FakeOffice(electronic,
          result: const CodSubmitResult(
              cashSubmitted: '0.00', electronicTotals: {'fawran': '80.00'}));
      final p = await loaded(office);
      final answers = await Future.wait([p.confirmElectronic(), p.confirmElectronic()]);
      expect(answers, [true, false]);
      expect(office.sent, hasLength(1));
      expect(p.submittedAmount, '0.00');
      expect(p.lastElectronicItems.single.taskId, 9);
      expect(p.lastElectronicTotals, {'fawran': '80.00'});
      expect(p.electronicItems, isEmpty);
    });

    test('shows a refusal as sent', () async {
      final p = await loaded(FakeOffice(electronic, refusal: _refused));
      expect(await p.confirmElectronic(), isFalse);
      expect(p.error, 'Ask the office.');
      expect(p.canConfirm, isTrue);
    });

    test('reloads after no answer, and never tries again by itself', () async {
      final office = FakeOffice(electronic, refusal: _noAnswer);
      final p = await loaded(office);
      expect(await p.confirmElectronic(), isFalse);
      expect(office.loads, 2);
      expect(office.sent, hasLength(1));
      expect(p.error, contains('check it before you submit again'));
    });

    test('is not possible on a list that failed to load', () async {
      // A failed reload empties the list: that is not the same as having no cash.
      final office = FakeOffice({...electronic, 'tasks': [codTask(1)]});
      final p = await loaded(office);
      office.loadError = _noAnswer;
      await p.load();
      expect(p.tasks, isEmpty);
      expect(p.canConfirm, isFalse);
      expect(await p.confirmElectronic(), isFalse);
      expect(office.sent, isEmpty);
    });
  });

  test('a hand-in keeps the electronic payments it closed, split included', () async {
    final p = await loaded(FakeOffice({
      'tasks': [codTask(1), codTask(2)],
      'electronic_items': [
        codPaid(9, {'fawran': '75.00'}),
      ],
      'electronic_totals': {'fawran': '75.00'},
    }))
      ..toggle(1);
    p.setSplit({'cash': '300.00', 'fawran': '200.00'});
    expect(await p.submitSelected(), isTrue);
    expect(p.lastElectronicItems.map((i) => i.taskId), [9, 1]);
    expect(p.lastElectronicTotals, {'fawran': '275.00'}); // the server sent none
    expect(p.electronicItems, isEmpty);
  });

  test('the demo data agrees with itself', () async {
    final p = CodReconcileProvider(MockApiService());
    await p.load();
    p.selectAll();
    expect(p.selectedAmount, '300.50');
    expect(p.pending!.totalPendingCod, '300.50');
    expect(p.amountDue, '300.50');
  });

  test('the demo can start with electronic payments only, and confirms them', () async {
    final p = CodReconcileProvider(MockApiService(cashPending: false));
    await p.load();
    expect(p.tasks, isEmpty);
    expect(await p.confirmElectronic(), isTrue);
    expect(p.lastElectronicTotals['fawran'], '75.00');
    expect(p.electronicItems, isEmpty);
  });
}
