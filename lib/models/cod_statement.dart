import 'cod_pending.dart';
import 'json_utils.dart';

/// One COD hand-in: its cash and the electronic money it closed, together.
/// The figures are the server's display strings, never worked out here.
class CodStatement {
  /// The cash deposited. Below zero the office pays the driver.
  final String cash;

  /// What separates [cash] from the sum of [cashItems]: refunds, or a later
  /// change by the office. Signed.
  final String cashAdjustment;
  final String total;
  final List<CodCashItem> cashItems;
  final List<CodElectronicItem> electronicItems;

  /// The totals of [electronicItems] by method; a card leg is under 'card'.
  final Map<String, String> electronicTotals;

  const CodStatement({
    required this.cash,
    this.cashAdjustment = '0.00',
    required this.total,
    this.cashItems = const [],
    this.electronicItems = const [],
    this.electronicTotals = const {},
  });

  /// Electronic payments confirmed with no cash at all. An order refunded in full
  /// also comes to 0.00, but that is a cash hand-in.
  bool get isConfirmation =>
      cashItems.isEmpty &&
      electronicItems.isNotEmpty &&
      sumMoney([cash]) == '0.00' &&
      sumMoney([cashAdjustment]) == '0.00';

  /// Null for other transaction types and older servers. Also without a figure:
  /// a missing amount must not read as 0.
  static CodStatement? fromJson(Object? v) {
    final j = jmap(v);
    final cash = jmoneyOrNull(j['cash']);
    final total = jmoneyOrNull(j['total']);
    if (cash == null || total == null) return null;
    return CodStatement(
      cash: cash,
      cashAdjustment: jmoneyOrNull(j['cash_adjustment']) ?? '0.00',
      total: total,
      cashItems: CodCashItem.listFromJson(j['cash_items']),
      electronicItems: CodElectronicItem.listFromJson(j['electronic_items']),
      electronicTotals: jmoneyMap(j['electronic_totals']),
    );
  }
}

/// The cash of one order in a hand-in, before refunds.
class CodCashItem {
  final int? taskId;
  final String? taskNumber;
  final String? orderNumber;
  final String? customerName;
  final DateTime? collectedAt;
  final String amount;

  const CodCashItem({
    this.taskId,
    this.taskNumber,
    this.orderNumber,
    this.customerName,
    this.collectedAt,
    required this.amount,
  });

  /// Entries without an amount are skipped.
  static List<CodCashItem> listFromJson(Object? v) => [
        for (final e in jlist(v).whereType<Map>())
          if (jmoneyOrNull(e['amount']) case final amount?)
            CodCashItem(
              taskId: jintOrNull(e['task_id']),
              taskNumber: jstrOrNull(e['task_number']),
              orderNumber: jstrOrNull(e['order_number']),
              customerName: jstrOrNull(e['customer_name']),
              collectedAt: jdate(e['collected_at']),
              amount: amount,
            ),
      ];
}
