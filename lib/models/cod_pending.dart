import 'json_utils.dart';

/// Pending COD summary from `GET driver/cod/pending/`.
/// Money fields are display strings.
class CodPending {
  final int count;
  final String totalPendingCod;
  final List<CodPendingTask> tasks;

  /// Fawran / link / card money the next hand-in closes, including jobs settled
  /// at the door that are not in [tasks]. A mixed job is in both: never add the
  /// two together.
  final List<CodElectronicItem> electronicItems;

  /// The totals of [electronicItems] by method; a card leg is under 'card'.
  final Map<String, String> electronicTotals;

  /// Refunds the driver paid at the door, which the server takes off the next
  /// hand-in whatever is in it. Signed; null from an older backend.
  final String? doorRefunds;

  const CodPending({
    this.count = 0,
    this.totalPendingCod = '0',
    this.tasks = const [],
    this.electronicItems = const [],
    this.electronicTotals = const {},
    this.doorRefunds,
  });

  /// The same list with only the cash to hand in for each job. An order paid part
  /// by card owes just its cash part; one paid fully by card is left out.
  CodPending cashOnly(Map<int, String> handin) {
    final cash = [
      for (final t in tasks)
        if (handin[t.taskId] case final amount?) t.withAmount(amount),
    ];
    return CodPending(
      count: cash.length,
      totalPendingCod: totalPendingCod,
      tasks: cash,
      electronicItems: electronicItems,
      electronicTotals: electronicTotals,
      doorRefunds: doorRefunds,
    );
  }

  factory CodPending.fromJson(Map<String, dynamic> j) => CodPending(
        count: jint(j['count']),
        totalPendingCod: jmoney(j['total_pending_cod']),
        tasks: jlist(j['tasks'])
            .whereType<Map>()
            .map((e) => CodPendingTask.fromJson(e.cast<String, dynamic>()))
            .toList(),
        electronicItems: CodElectronicItem.listFromJson(j['electronic_items']),
        electronicTotals: jmoneyMap(j['electronic_totals']),
        doorRefunds: jmoneyOrNull(j['door_refunds']),
      );
}

/// One non-cash part of a collection. [method] is the server's key: a card leg
/// is 'pos'.
class CodLeg {
  final String method;
  final String amount;
  final String reference;

  const CodLeg({required this.method, required this.amount, this.reference = ''});

  /// Entries without a method or an amount are skipped.
  static List<CodLeg> listFromJson(Object? v) => [
        for (final e in jlist(v).whereType<Map>())
          if ((jstr(e['method']), jmoneyOrNull(e['amount'])) case (final method, final amount?)
              when method.isNotEmpty)
            CodLeg(method: method, amount: amount, reference: jstr(e['reference'])),
      ];
}

/// One job's (or one task-less collection's) electronic money.
class CodElectronicItem {
  final int? taskId;
  final String? taskNumber;
  final String? orderNumber;
  final String? customerName;
  final DateTime? collectedAt;
  final List<CodLeg> legs;

  const CodElectronicItem({
    this.taskId,
    this.taskNumber,
    this.orderNumber,
    this.customerName,
    this.collectedAt,
    this.legs = const [],
  });

  /// Entries with no usable leg carry no money and are skipped.
  static List<CodElectronicItem> listFromJson(Object? v) => [
        for (final e in jlist(v).whereType<Map>())
          if (CodLeg.listFromJson(e['legs']) case final legs when legs.isNotEmpty)
            CodElectronicItem(
              taskId: jintOrNull(e['task_id']),
              taskNumber: jstrOrNull(e['task_number']),
              orderNumber: jstrOrNull(e['order_number']),
              customerName: jstrOrNull(e['customer_name']),
              collectedAt: jdate(e['collected_at']),
              legs: legs,
            ),
      ];
}

/// A single COD-bearing task awaiting settlement.
class CodPendingTask {
  final int taskId;
  final String taskNumber;
  final String? orderNumber;
  final String? customerName;
  final String codCollectedAmount;
  final DateTime? codCollectedAt;

  /// The cash still to hand in for this job; null from an older backend.
  final String? cashAmount;

  /// Everything taken at the door (COD and delivery fee): what a split must add up
  /// to. Null from an older backend.
  final String? collectedTotal;

  /// True when the job had a cash part before refunds, so it must be handed in
  /// even at 0.00; null when the server did not say.
  final bool? needsHandin;
  final String? paymentMethod;

  /// The non-cash part(s); empty for plain cash.
  final List<CodLeg> legs;

  const CodPendingTask({
    required this.taskId,
    required this.taskNumber,
    this.orderNumber,
    this.customerName,
    this.codCollectedAmount = '0',
    this.codCollectedAt,
    this.cashAmount,
    this.collectedTotal,
    this.needsHandin,
    this.paymentMethod,
    this.legs = const [],
  });

  CodPendingTask withAmount(String amount) => CodPendingTask(
        taskId: taskId,
        taskNumber: taskNumber,
        orderNumber: orderNumber,
        customerName: customerName,
        codCollectedAmount: amount,
        codCollectedAt: codCollectedAt,
        cashAmount: cashAmount,
        collectedTotal: collectedTotal,
        needsHandin: needsHandin,
        paymentMethod: paymentMethod,
        legs: legs,
      );

  factory CodPendingTask.fromJson(Map<String, dynamic> j) => CodPendingTask(
        taskId: jint(j['task_id']),
        taskNumber: jstr(j['task_number']),
        orderNumber: jstrOrNull(j['order_number']),
        customerName: jstrOrNull(j['customer_name']),
        codCollectedAmount: jmoney(j['cod_collected_amount']),
        codCollectedAt: jdate(j['cod_collected_at']),
        cashAmount: jmoneyOrNull(j['cash_amount']),
        collectedTotal: jmoneyOrNull(j['collected_total']),
        needsHandin: switch (j['needs_handin']) { final bool b => b, _ => null },
        paymentMethod: jstrOrNull(j['payment_method']),
        legs: CodLeg.listFromJson(j['legs']),
      );
}
