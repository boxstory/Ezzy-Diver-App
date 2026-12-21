import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/widgets/dialogs.dart';

void main() {
  test('FailReason exposes backend wire values and labels', () {
    expect(FailReason.customerNotHome.wire, 'customer_not_home');
    expect(FailReason.addressNotFound.wire, 'address_not_found');
    expect(FailReason.customerRequestedReschedule.wire, 'customer_requested_reschedule');
    expect(FailReason.codAmountDispute.wire, 'cod_amount_dispute');
    expect(FailReason.other.wire, 'other');
    // Every reason has a non-empty human label.
    for (final r in FailReason.values) {
      expect(r.label.trim(), isNotEmpty);
    }
  });

  test('FailResult carries reason, reason code and optional photo', () {
    const r = FailResult('Nobody answered', reasonCode: 'customer_not_home', photoPath: 'p.jpg');
    expect(r.reason, 'Nobody answered');
    expect(r.reasonCode, 'customer_not_home');
    expect(r.photoPath, 'p.jpg');
  });

  test('mock addFailureReason accepts a reason code + photo and returns failed', () async {
    final api = MockApiService();
    final o = await api.addFailureReason('ORD-001', 'No answer',
        reasonCode: 'customer_not_home', photoPath: 'x.jpg', lat: 25.1, lng: 51.2);
    expect(o.status, OrderStatus.failed);
    expect(o.failureReason, 'No answer');
  });

  test('a queued fail replays reason code / photo / gps after a cold start', () async {
    SharedPreferences.setMockInitialValues({});
    await OfflineQueue().add('ORD-001', 'fail', {
      'reason': 'No answer',
      'reasonCode': 'customer_not_home',
      'photoPath': 'f.jpg',
      'lat': 25.1,
      'lng': 51.2,
    });

    final api = _CapturingFail();
    final items = await OfflineQueue().items();
    expect(items.single.type, 'fail');
    await items.single.run(api);

    expect(api.captured, {
      'orderId': 'ORD-001',
      'reason': 'No answer',
      'reasonCode': 'customer_not_home',
      'photoPath': 'f.jpg',
      'lat': 25.1,
      'lng': 51.2,
    });
  });
}

class _CapturingFail extends MockApiService {
  Map<String, Object?>? captured;
  @override
  Future<Order> addFailureReason(String orderId, String reason,
      {String? reasonCode, String? photoPath, double? lat, double? lng}) async {
    captured = {
      'orderId': orderId,
      'reason': reason,
      'reasonCode': reasonCode,
      'photoPath': photoPath,
      'lat': lat,
      'lng': lng,
    };
    return super.addFailureReason(orderId, reason);
  }
}
