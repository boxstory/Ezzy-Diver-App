import 'json_utils.dart';
import 'transaction.dart';

/// A settlement period from `GET driver/settlements/`. Money fields are
/// display strings. The detail endpoint adds [totalDeliveryCharges],
/// [notes] and the nested [transactions]; list items leave them empty.
class Settlement {
  final String code;
  final String status;
  final String statusDisplay;
  final DateTime? periodStart;
  final DateTime? periodEnd;
  final int totalDeliveries;
  final String grossEarnings;
  final String deductions;
  final String bonuses;
  final String netAmount;
  final String paymentMethod;
  final String paymentReference;
  final String? totalDeliveryCharges;
  final String? notes;
  final List<Transaction> transactions;
  final DateTime? createdAt;
  final DateTime? approvedAt;
  final DateTime? paidAt;

  const Settlement({
    required this.code,
    required this.status,
    required this.statusDisplay,
    this.periodStart,
    this.periodEnd,
    this.totalDeliveries = 0,
    this.grossEarnings = '0',
    this.deductions = '0',
    this.bonuses = '0',
    this.netAmount = '0',
    this.paymentMethod = '',
    this.paymentReference = '',
    this.totalDeliveryCharges,
    this.notes,
    this.transactions = const [],
    this.createdAt,
    this.approvedAt,
    this.paidAt,
  });

  factory Settlement.fromJson(Map<String, dynamic> j) => Settlement(
        code: jstr(j['settlement_code']),
        status: jstr(j['status']),
        statusDisplay: jstr(j['status_display'], jstr(j['status'])),
        periodStart: jdate(j['period_start']),
        periodEnd: jdate(j['period_end']),
        totalDeliveries: jint(j['total_deliveries']),
        grossEarnings: jmoney(j['gross_earnings']),
        deductions: jmoney(j['deductions']),
        bonuses: jmoney(j['bonuses']),
        netAmount: jmoney(j['net_amount']),
        paymentMethod: jstr(j['payment_method']),
        paymentReference: jstr(j['payment_reference']),
        totalDeliveryCharges: jstrOrNull(j['total_delivery_charges']),
        notes: jstrOrNull(j['notes']),
        transactions: jlist(j['transactions'])
            .whereType<Map>()
            .map((e) => Transaction.fromJson(e.cast<String, dynamic>()))
            .toList(),
        createdAt: jdate(j['created_at']),
        approvedAt: jdate(j['approved_at']),
        paidAt: jdate(j['paid_at']),
      );
}
