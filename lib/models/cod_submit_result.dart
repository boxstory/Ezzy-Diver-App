import 'json_utils.dart';

/// Result of a COD submission. Two backend shapes converge here:
/// a single-task submit (`POST driver/cod/submit/`) and a bulk submit
/// (`POST driver/cod/submit-bulk/`). Money fields are display strings.
class CodSubmitResult {
  final String transactionCode;
  final String codAmount;
  final String codInHand;
  final int tasksSettled;
  final DateTime? submittedAt;

  const CodSubmitResult({
    this.transactionCode = '',
    this.codAmount = '0',
    this.codInHand = '0',
    this.tasksSettled = 0,
    this.submittedAt,
  });

  /// Single-task shape: `cod_amount`, `cod_in_hand`, one task settled.
  factory CodSubmitResult.single(Map<String, dynamic> j) => CodSubmitResult(
        transactionCode: jstr(j['transaction_code']),
        codAmount: jmoney(j['cod_amount']),
        codInHand: jmoney(j['cod_in_hand']),
        tasksSettled: 1,
        submittedAt: jdate(j['submitted_at']),
      );

  /// Bulk shape: `submitted_amount`, `cod_in_hand_after`, `tasks_settled`.
  factory CodSubmitResult.bulk(Map<String, dynamic> j) => CodSubmitResult(
        transactionCode: jstr(j['transaction_code']),
        codAmount: jmoney(j['submitted_amount']),
        codInHand: jmoney(j['cod_in_hand_after']),
        tasksSettled: jint(j['tasks_settled']),
        submittedAt: jdate(j['submitted_at']),
      );
}
