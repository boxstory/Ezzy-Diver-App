import 'cod_statement.dart';
import 'json_utils.dart';

/// A driver wallet transaction from `GET driver/transactions/`.
/// Money fields are display strings.
class Transaction {
  final String code;
  final String type;
  final String typeDisplay;
  final String amount;
  final String description;
  final String paymentMethod;
  final String referenceNumber;
  final int? taskId;
  final String? taskNumber;
  final String? settlementCode;
  final String codInHandAfter;
  final String walletBalanceAfter;
  final String pendingEarningsAfter;
  final String? notes;
  final DateTime? createdAt;

  /// Cash and electronic payments of a COD hand-in; null for other types, in lists
  /// and from an older server.
  final CodStatement? statement;

  const Transaction({
    required this.code,
    required this.type,
    required this.typeDisplay,
    required this.amount,
    this.description = '',
    this.paymentMethod = '',
    this.referenceNumber = '',
    this.taskId,
    this.taskNumber,
    this.settlementCode,
    this.codInHandAfter = '0',
    this.walletBalanceAfter = '0',
    this.pendingEarningsAfter = '0',
    this.notes,
    this.createdAt,
    this.statement,
  });

  /// The customers' cash passing through the driver's hands: never his earnings.
  static const _cashOut = {'cod_deposit', 'cod_driver_settle', 'cod_return', 'door_refund'};
  static const _cashIn = {'cod_collection', 'fee_collection'};
  bool get isCustomerCash => _cashOut.contains(type) || _cashIn.contains(type);

  /// The amount as it moves for the driver, with its sign. The server books cash
  /// handed in or refunded as a positive number; here it leaves his hands.
  String get signedAmount {
    final raw = amount.trim();
    final negative = raw.startsWith('-');
    final plain = negative ? raw.substring(1) : raw;
    if ((double.tryParse(plain) ?? 0) == 0) return plain;
    return negative != _cashOut.contains(type) ? '-$plain' : '+$plain';
  }

  bool get isOut => signedAmount.startsWith('-');

  factory Transaction.fromJson(Map<String, dynamic> j) => Transaction(
        code: jstr(j['transaction_code']),
        type: jstr(j['transaction_type']),
        typeDisplay: jstr(j['transaction_type_display'], jstr(j['transaction_type'])),
        amount: jmoney(j['amount']),
        description: jstr(j['description']),
        paymentMethod: jstr(j['payment_method']),
        referenceNumber: jstr(j['reference_number']),
        taskId: jintOrNull(j['task_id']),
        taskNumber: jstrOrNull(j['task_number']),
        settlementCode: jstrOrNull(j['settlement_code']),
        codInHandAfter: jmoney(j['cod_in_hand_after']),
        walletBalanceAfter: jmoney(j['wallet_balance_after']),
        pendingEarningsAfter: jmoney(j['pending_earnings_after']),
        notes: jstrOrNull(j['notes']),
        createdAt: jdate(j['created_at']),
        statement: CodStatement.fromJson(j['statement']),
      );
}
