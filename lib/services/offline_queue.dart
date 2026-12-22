import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/order.dart';
import '../models/contact.dart';
import 'api_exception.dart';
import 'api_service.dart';

/// A change the driver made that the server has not confirmed yet.
class PendingAction {
  final String id;
  final String orderId;
  final String type; // start | deliver | fail | postpone | edit_location | contact
  final Map<String, dynamic> data;
  final DateTime createdAt;
  const PendingAction(this.id, this.orderId, this.type, this.data, this.createdAt);

  Map<String, dynamic> toJson() =>
      {'id': id, 'orderId': orderId, 'type': type, 'data': data, 'createdAt': createdAt.toIso8601String()};

  factory PendingAction.fromJson(Map<String, dynamic> j) => PendingAction(
        j['id'] as String,
        j['orderId'] as String,
        j['type'] as String,
        (j['data'] as Map).cast<String, dynamic>(),
        DateTime.parse(j['createdAt'] as String),
      );

  /// The payment split is stored as a JSON string so it survives SharedPreferences;
  /// accept a Map too, defensively. Empty/absent → null.
  static Map<String, String>? _splitFrom(Object? raw) {
    Object? decoded = raw;
    if (raw is String) {
      if (raw.isEmpty) return null;
      decoded = jsonDecode(raw);
    }
    if (decoded is Map && decoded.isNotEmpty) {
      return decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
    }
    return null;
  }

  Future<Order> run(ApiService api) => switch (type) {
        'start' => api.updateOrderStatus(orderId, OrderStatus.inProgress),
        'deliver' => api.addProofOfDelivery(orderId, File(data['path'] as String),
            receivedBy: data['receivedBy'] as String?,
            otp: data['otp'] as String?,
            codCollected: data['codCollected'] as bool? ?? false,
            collectedAmount: data['collectedAmount'] as String?,
            paymentMethod: data['paymentMethod'] as String?,
            paymentSplit: _splitFrom(data['paymentSplit']),
            paymentReference: data['paymentReference'] as String?,
            feeUnpaidReason: data['feeUnpaidReason'] as String?,
            refundPaid: data['refundPaid'] as bool? ?? false,
            refundAmount: data['refundAmount'] as String?,
            signaturePath: data['signaturePath'] as String?,
            lat: (data['lat'] as num?)?.toDouble(),
            lng: (data['lng'] as num?)?.toDouble()),
        'fail' => api.addFailureReason(orderId, data['reason'] as String,
            reasonCode: data['reasonCode'] as String?,
            photoPath: data['photoPath'] as String?,
            lat: (data['lat'] as num?)?.toDouble(),
            lng: (data['lng'] as num?)?.toDouble()),
        'postpone' => api.postponeOrder(orderId, DateTime.parse(data['when'] as String)),
        'edit_location' => api.editOrderLocation(orderId,
            lat: (data['lat'] as num?)?.toDouble(),
            lng: (data['lng'] as num?)?.toDouble(),
            zone: data['zone'] as String?,
            street: data['street'] as String?,
            building: data['building'] as String?,
            unit: data['unit'] as String?),
        'contact' => api.logContactAttempts(
            orderId,
            (jsonDecode(data['attempts'] as String) as List)
                .map((e) => ContactAttempt.fromJson(e as Map))
                .toList(),
            outcome: data['outcome'] as String,
            trackingUnavailable: data['trackingUnavailable'] as bool),
        _ => throw ApiException(ApiErrorKind.unknown, 'Unknown action $type'),
      };
}

/// Saves unsent changes on the phone so a lost signal never loses work (gap 11).
/// Actions are sent in the order they were made.
class OfflineQueue {
  static const _key = 'ezzy_pending_actions';
  List<PendingAction>? _items;
  int _counter = 0;

  Future<List<PendingAction>> items() async {
    if (_items != null) return _items!;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    _items = raw == null
        ? []
        : (jsonDecode(raw) as List).map((e) => PendingAction.fromJson((e as Map).cast<String, dynamic>())).toList();
    return _items!;
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_items!.map((e) => e.toJson()).toList()));
  }

  Future<PendingAction> add(String orderId, String type, Map<String, dynamic> data) async {
    final list = await items();
    final a = PendingAction('${DateTime.now().microsecondsSinceEpoch}-${_counter++}', orderId, type, data, DateTime.now());
    list.add(a);
    await _persist();
    return a;
  }

  Future<void> remove(String id) async {
    (await items()).removeWhere((a) => a.id == id);
    await _persist();
  }

  Future<bool> hasPendingFor(String orderId) async => (await items()).any((a) => a.orderId == orderId);

  Future<void> clear() async {
    _items = [];
    await _persist();
  }

  /// Sends queued actions in order. Stops at the first one that still cannot be
  /// sent (no signal), and drops ones the server rejects for good, reporting them.
  Future<({List<Order> synced, List<String> rejected})> flush(ApiService api) async {
    final synced = <Order>[];
    final rejected = <String>[];
    for (final a in List.of(await items())) {
      try {
        synced.add(await a.run(api));
        await remove(a.id);
      } on ApiException catch (e) {
        if (e.isRetryable) break;
        if (e.kind == ApiErrorKind.unauthorized) break; // keep it until the driver signs in again
        rejected.add('${a.orderId}: ${e.userMessage}');
        await remove(a.id);
      }
    }
    return (synced: synced, rejected: rejected);
  }
}
