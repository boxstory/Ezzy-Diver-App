import 'json_utils.dart';

/// Pending COD summary from `GET driver/cod/pending/`.
/// Money fields are display strings.
class CodPending {
  final int count;
  final String totalPendingCod;
  final List<CodPendingTask> tasks;

  const CodPending({
    this.count = 0,
    this.totalPendingCod = '0',
    this.tasks = const [],
  });

  /// The same list with only the cash to hand in for each job. An order paid part
  /// by card owes just its cash part; one paid fully by card is left out.
  CodPending cashOnly(Map<int, String> handin) {
    final cash = [
      for (final t in tasks)
        if (handin[t.taskId] case final amount?) t.withAmount(amount),
    ];
    return CodPending(count: cash.length, totalPendingCod: totalPendingCod, tasks: cash);
  }

  factory CodPending.fromJson(Map<String, dynamic> j) => CodPending(
        count: jint(j['count']),
        totalPendingCod: jmoney(j['total_pending_cod']),
        tasks: jlist(j['tasks'])
            .whereType<Map>()
            .map((e) => CodPendingTask.fromJson(e.cast<String, dynamic>()))
            .toList(),
      );
}

/// A single COD-bearing task awaiting settlement.
class CodPendingTask {
  final int taskId;
  final String taskNumber;
  final String? orderNumber;
  final String? customerName;
  final String codCollectedAmount;
  final DateTime? codCollectedAt;

  const CodPendingTask({
    required this.taskId,
    required this.taskNumber,
    this.orderNumber,
    this.customerName,
    this.codCollectedAmount = '0',
    this.codCollectedAt,
  });

  CodPendingTask withAmount(String amount) => CodPendingTask(
        taskId: taskId,
        taskNumber: taskNumber,
        orderNumber: orderNumber,
        customerName: customerName,
        codCollectedAmount: amount,
        codCollectedAt: codCollectedAt,
      );

  factory CodPendingTask.fromJson(Map<String, dynamic> j) => CodPendingTask(
        taskId: jint(j['task_id']),
        taskNumber: jstr(j['task_number']),
        orderNumber: jstrOrNull(j['order_number']),
        customerName: jstrOrNull(j['customer_name']),
        codCollectedAmount: jmoney(j['cod_collected_amount']),
        codCollectedAt: jdate(j['cod_collected_at']),
      );
}
