import 'json_utils.dart';
import 'order.dart';

/// A job nobody is on yet that this driver may take (the PWA's New tab).
class OpenJob {
  /// Numeric task id: the accept endpoint takes this, not the DLT-... number.
  final int taskId;
  final String seller;
  final Order order;
  const OpenJob({required this.taskId, required this.order, this.seller = ''});

  factory OpenJob.fromJson(Map<String, dynamic> j) => OpenJob(
        taskId: jint(j['taskId']),
        seller: jstr(j['seller']),
        order: Order.fromJson(jmap(j['order'])),
      );
}

/// A parcel the driver still holds and must bring back.
class ParcelReturn {
  final String id;
  final String seller;
  final String recipient;

  /// failed | cancelled | returned
  final String reason;
  final String returnTo;
  final DateTime? dueAt;
  final bool overdue;

  /// The number on the label; empty from an older server.
  final String orderNumber;

  /// The driver said he gave it to the staff; they have not scanned it in yet.
  final bool handedIn;
  const ParcelReturn({
    required this.id,
    this.orderNumber = '',
    this.handedIn = false,
    this.seller = '',
    this.recipient = '',
    this.reason = '',
    this.returnTo = '',
    this.dueAt,
    this.overdue = false,
  });

  factory ParcelReturn.fromJson(Map<String, dynamic> j) => ParcelReturn(
        id: jstr(j['id']),
        seller: jstr(j['seller']),
        recipient: jstr(j['recipient']),
        reason: jstr(j['reason']),
        returnTo: jstr(j['returnTo']),
        dueAt: jdate(j['dueAt']),
        overdue: jbool(j['overdue']),
        orderNumber: jstr(j['orderNumber']),
        handedIn: jbool(j['handedIn']),
      );

  String get displayNumber => orderNumber.isEmpty ? id : orderNumber;
}

/// One line of [CashSummary]. The amount is a decimal string, never a double.
class CashLine {
  final String amount;
  final int orders;
  const CashLine({this.amount = '0.00', this.orders = 0});

  factory CashLine.fromJson(Object? v) {
    final j = jmap(v);
    return CashLine(amount: jmoney(j['amount']), orders: jint(j['orders']));
  }
}

/// A bar at the top of the PWA's pages: cash to hand in, parcels to bring back.
/// The server decides when it shows and what it says.
class DriverNotice {
  /// cash | parcels
  final String kind;

  /// True when new orders are stopped until it is dealt with.
  final bool urgent;
  final String title;
  final String body;
  const DriverNotice({required this.kind, required this.title, this.body = '', this.urgent = false});

  bool get isParcels => kind == 'parcels';

  factory DriverNotice.fromJson(Object? v) {
    final j = jmap(v);
    return DriverNotice(
      kind: jstr(j['kind']),
      title: jstr(j['title']),
      body: jstr(j['body']),
      urgent: jbool(j['urgent']),
    );
  }
}

/// Collections since the last hand-in, by payment method.
class CashSummary {
  final DateTime? since;
  final CashLine cash, fawran, card, link, prepaid;
  final String total;
  final List<DriverNotice> notices;

  /// Task id -> cash to hand in for it (card and Fawran parts left out); null when
  /// the server does not send it.
  final Map<int, String>? handin;

  /// Handed in, still to be confirmed by the office; '0.00' when none or not sent.
  final String submitted;
  const CashSummary({
    this.since,
    this.cash = const CashLine(),
    this.fawran = const CashLine(),
    this.card = const CashLine(),
    this.link = const CashLine(),
    this.prepaid = const CashLine(),
    this.total = '0.00',
    this.notices = const [],
    this.handin,
    this.submitted = '0.00',
  });

  factory CashSummary.fromJson(Map<String, dynamic> j) => CashSummary(
        since: jdate(j['since']),
        cash: CashLine.fromJson(j['cash']),
        fawran: CashLine.fromJson(j['fawran']),
        card: CashLine.fromJson(j['card']),
        link: CashLine.fromJson(j['link']),
        prepaid: CashLine.fromJson(j['prepaid']),
        total: jmoney(j['total']),
        notices: [
          if (j['notices'] is List)
            for (final n in j['notices'] as List) DriverNotice.fromJson(n),
        ],
        handin: j['handin'] is Map
            ? {for (final e in (j['handin'] as Map).entries) jint(e.key): jmoney(e.value)}
            : null,
        submitted: jmoney(j['submitted']),
      );
}
