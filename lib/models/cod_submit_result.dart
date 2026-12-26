import 'cod_pending.dart';
import 'json_utils.dart';

/// Result of a COD submission. Three backend shapes converge here:
/// a single-task submit (`POST driver/cod/submit/`), a bulk submit
/// (`POST driver/cod/submit-bulk/`) and a confirmation of electronic payments
/// with no cash (`POST driver/cod/confirm-electronic/`). Money fields are
/// display strings.
class CodSubmitResult {
  final String transactionCode;
  final String codAmount;
  final String codInHand;
  final int tasksSettled;
  final DateTime? submittedAt;

  /// The cash deposited, net of refunds paid at the door; null when the server
  /// did not send it.
  final String? cashSubmitted;

  /// The non-cash part(s) of the job; only a single-task submit has them.
  final List<CodLeg> legs;

  /// All the electronic money this hand-in closed, by method.
  final Map<String, String> electronicTotals;

  const CodSubmitResult({
    this.transactionCode = '',
    this.codAmount = '0',
    this.codInHand = '0',
    this.tasksSettled = 0,
    this.submittedAt,
    this.cashSubmitted,
    this.legs = const [],
    this.electronicTotals = const {},
  });

  /// Single-task shape: `cod_amount`, `cod_in_hand`, one task settled.
  factory CodSubmitResult.single(Map<String, dynamic> j) => CodSubmitResult(
        transactionCode: jstr(j['transaction_code']),
        codAmount: jmoney(j['cod_amount']),
        codInHand: jmoney(j['cod_in_hand']),
        tasksSettled: 1,
        submittedAt: jdate(j['submitted_at']),
        cashSubmitted: jmoneyOrNull(j['cash_submitted']),
        legs: CodLeg.listFromJson(j['legs']),
        electronicTotals: jmoneyMap(j['electronic_totals']),
      );

  /// Bulk shape: `submitted_amount`, `cod_in_hand_after`, `tasks_settled`.
  factory CodSubmitResult.bulk(Map<String, dynamic> j) => CodSubmitResult(
        transactionCode: jstr(j['transaction_code']),
        codAmount: jmoney(j['submitted_amount']),
        codInHand: jmoney(j['cod_in_hand_after']),
        tasksSettled: jint(j['tasks_settled']),
        submittedAt: jdate(j['submitted_at']),
        cashSubmitted: jmoneyOrNull(j['cash_submitted']),
        electronicTotals: jmoneyMap(j['electronic_totals']),
      );

  /// Confirm shape: a hand-in of 0.00 cash that settles no task.
  factory CodSubmitResult.confirm(Map<String, dynamic> j) => CodSubmitResult(
        transactionCode: jstr(j['transaction_code']),
        submittedAt: jdate(j['submitted_at']),
        cashSubmitted: jmoneyOrNull(j['cash_submitted']),
        electronicTotals: jmoneyMap(j['electronic_totals']),
      );
}
