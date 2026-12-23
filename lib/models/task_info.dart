import 'json_utils.dart';

/// Display facts the driver PWA prints on a task card (the order JSON's `card`
/// block). Null on an [Order] when the server is older and does not send them.
class TaskInfo {
  /// Numeric task id: the accept endpoint takes this, not the DLT-... number.
  final int taskId;
  final String orderNumber;
  final String seller;

  /// The server's exact status (assigned, accepted, picked_up...). [OrderStatus]
  /// folds these into five.
  final String taskStatus;

  /// single | hub_delivery | return_to_client | collect_from_customer
  final String leg;
  final DateTime? date;
  final String speed;
  final String zoneName;
  final String addressText;

  /// What the PWA prints after "Collect". Display only; the money flow uses
  /// the order's `collect`.
  final String due;
  final bool onlinePaid;
  final String? earnings;
  final String? orderNote;

  const TaskInfo({
    this.taskId = 0,
    this.orderNumber = '',
    this.seller = '',
    this.taskStatus = '',
    this.leg = '',
    this.date,
    this.speed = '',
    this.zoneName = '',
    this.addressText = '',
    this.due = '0.00',
    this.onlinePaid = false,
    this.earnings,
    this.orderNote,
  });

  static TaskInfo? fromJson(Object? v) {
    if (v is! Map) return null;
    final j = v.cast<String, dynamic>();
    String? opt(String k) => j[k] == null || '${j[k]}'.isEmpty ? null : '${j[k]}';
    return TaskInfo(
      taskId: jint(j['taskId']),
      orderNumber: jstr(j['orderNumber']),
      seller: jstr(j['seller']),
      taskStatus: jstr(j['taskStatus']),
      leg: jstr(j['leg']),
      date: jdate(j['date']),
      speed: jstr(j['speed']),
      zoneName: jstr(j['zoneName']),
      addressText: jstr(j['addressText']),
      due: jmoney(j['due']),
      onlinePaid: jbool(j['onlinePaid']),
      earnings: opt('earnings'),
      orderNote: opt('orderNote'),
    );
  }

  TaskInfo withStatus(String status) => TaskInfo(
        taskId: taskId,
        orderNumber: orderNumber,
        seller: seller,
        taskStatus: status,
        leg: leg,
        date: date,
        speed: speed,
        zoneName: zoneName,
        addressText: addressText,
        due: due,
        onlinePaid: onlinePaid,
        earnings: earnings,
        orderNote: orderNote,
      );

  Map<String, dynamic> toJson() => {
        'taskId': taskId,
        'orderNumber': orderNumber,
        'seller': seller,
        'taskStatus': taskStatus,
        'leg': leg,
        'date': date?.toIso8601String(),
        'speed': speed,
        'zoneName': zoneName,
        'addressText': addressText,
        'due': due,
        'onlinePaid': onlinePaid,
        'earnings': earnings,
        'orderNote': orderNote,
      };
}
