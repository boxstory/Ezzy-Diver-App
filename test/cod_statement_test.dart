import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/json_utils.dart';
import 'package:ezzy_delivery/models/transaction.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';

import 'cod_statement_fake.dart';

void main() {
  test('parses a full statement and keeps the server figures', () {
    final s = Transaction.fromJson(handInJson(mixedStatement())).statement!;
    expect((s.cash, s.cashAdjustment, s.total), ('430.00', '-20.00', '1610.50'));
    expect(s.cashItems.map((i) => i.amount), ['250.00', '200.00']);
    expect(s.cashItems.first.orderNumber, 'ORD-1');
    expect(s.cashItems.first.collectedAt, DateTime.utc(2026, 12, 20, 8, 10));
    expect(s.cashItems.last.taskNumber, 'T2');
    expect(s.cashItems.last.collectedAt, isNull);
    expect(s.electronicTotals['card'], '20.00');
    expect(s.electronicItems.first.legs.last.method, 'pos');
    expect(s.electronicItems.last.taskId, isNull);
    expect(s.isConfirmation, isFalse);
  });

  test('null, missing or without its figures: no statement', () {
    expect(Transaction.fromJson(handInJson(null)).statement, isNull);
    expect(Transaction.fromJson(handInJson(null)..remove('statement')).statement, isNull);
    expect(Transaction.fromJson(handInJson(mixedStatement()..remove('total'))).statement, isNull);
  });

  test('a negative hand-in keeps its sign; only a true 0.00 is a confirmation', () {
    final s = Transaction.fromJson(handInJson(negativeStatement())).statement!;
    expect((s.cash, s.cashAdjustment), ('-1150.00', '-1600.00'));
    expect(s.isConfirmation, isFalse);
    expect(Transaction.fromJson(handInJson(confirmedStatement())).statement!.isConfirmation, isTrue);
    final refunded = {...mixedStatement(), 'cash': '0.00', 'cash_adjustment': '-450.00'};
    expect(Transaction.fromJson(handInJson(refunded)).statement!.isConfirmation, isFalse);
  });

  group('the demo server', () {
    /// The halves add up, as they do on the real one.
    Future<Transaction> statementOf(MockApiService api, String code) async {
      final t = await api.getTransaction(code);
      final s = t.statement!;
      expect(t.code, code);
      expect(t.amount, s.cash);
      expect(sumMoney([...s.cashItems.map((i) => i.amount), s.cashAdjustment]), s.cash);
      expect(sumMoney([for (final i in s.electronicItems) for (final l in i.legs) l.amount]),
          sumMoney(s.electronicTotals.values));
      expect(sumMoney([s.cash, ...s.electronicTotals.values]), s.total);
      return t;
    }

    test('has a past hand-in with a statement, and none for other types', () async {
      final api = MockApiService();
      final list = await api.getTransactions();
      final past = list.singleWhere((t) => t.type == 'cod_deposit');
      expect((await statementOf(api, past.code)).statement!.cashItems, isNotEmpty);
      expect((await api.getTransaction('TXN-1001')).statement, isNull);
    });

    test('a split hand-in net of refunds', () async {
      final api = MockApiService(doorRefunds: '30.00');
      final r = await api.submitCod(7, paymentSplit: {'cash': '80.00', 'fawran': '40.00'});
      final s = (await statementOf(api, r.transactionCode)).statement!;
      expect((s.cash, s.cashAdjustment, s.total), ('50.00', '-30.00', '165.00'));
      expect(s.cashItems.single.orderNumber, 'ORD-007');
      expect(s.electronicItems.map((i) => i.orderNumber), containsAll(['ORD-011', 'ORD-007']));
      expect((await api.getTransactions()).first.code, r.transactionCode);
    });

    test('a bulk hand-in and a confirmation', () async {
      final api = MockApiService();
      final r = await api.submitCodBulk([7, 9]);
      final s = (await statementOf(api, r.transactionCode)).statement!;
      expect((s.cash, s.total, s.cashItems.length), ('300.50', '395.50', 2));

      final door = MockApiService(cashPending: false);
      final c = await door.confirmElectronic();
      final confirmed = (await statementOf(door, c.transactionCode)).statement!;
      expect(confirmed.isConfirmation, isTrue);
      expect(confirmed.total, '75.00');
    });
  });
}
