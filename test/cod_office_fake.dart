import 'package:ezzy_delivery/models/cod_pending.dart';
import 'package:ezzy_delivery/models/cod_submit_result.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';

/// One entry of `tasks` as the server sends it.
Map<String, dynamic> codTask(
  int id, {
  String? customer,
  String collected = '500.00',
  String? cash = '500.00',
  String? total = '500.00',
  bool? needsHandin = true,
  Map<String, String> legs = const {},
}) =>
    {
      'task_id': id,
      'task_number': 'T$id',
      'order_number': 'ORD-$id',
      'customer_name': customer ?? 'Customer $id',
      'cod_collected_amount': collected,
      'cod_collected_at': '2026-12-20T08:10:00Z',
      if (cash != null) 'cash_amount': cash,
      if (total != null) 'collected_total': total,
      if (needsHandin != null) 'needs_handin': needsHandin,
      'legs': codLegs(legs),
    };

List<Map<String, String>> codLegs(Map<String, String> legs, [String reference = '']) => [
      for (final e in legs.entries) {'method': e.key, 'amount': e.value, 'reference': reference},
    ];

/// One entry of `electronic_items`.
Map<String, dynamic> codPaid(int id, Map<String, String> legs, {String reference = ''}) => {
      'task_id': id,
      'task_number': 'T$id',
      'order_number': 'ORD-$id',
      'customer_name': 'Customer $id',
      'collected_at': '2026-12-20T08:10:00Z',
      'legs': codLegs(legs, reference),
    };

/// An office that serves [pending], records what it is sent and answers [result],
/// or throws [refusal]. A hand-in that goes through leaves [after] on the list.
class FakeOffice extends MockApiService {
  FakeOffice(this.pending, {this.after = const {}, this.refusal, this.result});

  Map<String, dynamic> pending;
  Map<String, dynamic> after;
  ApiException? refusal;
  CodSubmitResult? result;

  /// Thrown by the next loads while it is set.
  ApiException? loadError;
  int loads = 0;
  final List<Map<String, Object?>> sent = [];

  CodSubmitResult _answer(Map<String, Object?> call) {
    sent.add(call);
    if (refusal case final e?) throw e;
    pending = after;
    return result ?? const CodSubmitResult(tasksSettled: 1);
  }

  @override
  Future<CodPending> getPendingCod() async {
    loads++;
    if (loadError case final e?) throw e;
    return CodPending.fromJson(pending);
  }

  @override
  Future<CodSubmitResult> submitCod(int taskId,
          {String paymentMethod = 'cash', Map<String, String>? paymentSplit, String? notes}) async =>
      _answer({'one': taskId, 'method': paymentMethod, 'split': paymentSplit});

  @override
  Future<CodSubmitResult> submitCodBulk(List<int> taskIds,
          {String paymentMethod = 'cash', String? notes}) async =>
      _answer({'many': taskIds, 'method': paymentMethod});

  @override
  Future<CodSubmitResult> confirmElectronic({String? notes}) async => _answer({'confirm': true});
}
