import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Records the exact proof arguments it is called with, then delegates to the
/// in-memory mock so the order still flips to delivered.
class _CapturingApi extends MockApiService {
  Map<String, Object?>? captured;

  @override
  Future<Order> addProofOfDelivery(String orderId, File photo,
      {String? receivedBy,
      String? otp,
      bool codCollected = false,
      String? collectedAmount,
      String? paymentMethod,
      Map<String, String>? paymentSplit,
      String? paymentReference,
      String? feeUnpaidReason,
      bool refundPaid = false,
      String? refundAmount,
      String? signaturePath,
      double? lat,
      double? lng}) async {
    captured = {
      'orderId': orderId,
      'path': photo.path,
      'receivedBy': receivedBy,
      'otp': otp,
      'codCollected': codCollected,
      'collectedAmount': collectedAmount,
      'paymentMethod': paymentMethod,
      'paymentSplit': paymentSplit,
      'paymentReference': paymentReference,
      'feeUnpaidReason': feeUnpaidReason,
      'refundPaid': refundPaid,
      'refundAmount': refundAmount,
      'signaturePath': signaturePath,
      'lat': lat,
      'lng': lng,
    };
    return super.addProofOfDelivery(orderId, photo,
        receivedBy: receivedBy,
        otp: otp,
        codCollected: codCollected,
        collectedAmount: collectedAmount,
        paymentMethod: paymentMethod);
  }
}

void main() {
  test('mock addProofOfDelivery accepts the money/split args and returns delivered', () async {
    final api = MockApiService();
    final o = await api.addProofOfDelivery(
      'ORD-001',
      File('x.jpg'),
      codCollected: true,
      collectedAmount: '50.00',
      paymentMethod: 'cash',
    );
    expect(o.status, OrderStatus.delivered);
  });

  test('a queued deliver serializes and replays every field after a cold start', () async {
    SharedPreferences.setMockInitialValues({});
    final data = <String, dynamic>{
      'path': 'proof.jpg',
      'receivedBy': 'Alya',
      'otp': '1234',
      'codCollected': true,
      'collectedAmount': '200.00',
      'paymentMethod': 'fawran',
      'paymentSplit': jsonEncode({'cash': '150.00', 'fawran': '50.00'}),
      'paymentReference': 'FW-9',
      'feeUnpaidReason': 'seller_pays',
      'refundPaid': true,
      'refundAmount': '120.00',
      'signaturePath': 'sig.png',
      'lat': 25.28,
      'lng': 51.52,
    };
    // Enqueue + persist, then throw the in-memory copy away (cold start).
    await OfflineQueue().add('ORD-001', 'deliver', data);

    final api = _CapturingApi();
    final fresh = OfflineQueue();
    final items = await fresh.items();
    expect(items.single.type, 'deliver');
    await items.single.run(api);

    final c = api.captured!;
    expect(c['collectedAmount'], '200.00');
    expect(c['paymentMethod'], 'fawran');
    expect(c['paymentSplit'], {'cash': '150.00', 'fawran': '50.00'});
    expect(c['paymentReference'], 'FW-9');
    expect(c['feeUnpaidReason'], 'seller_pays');
    expect(c['refundPaid'], true);
    expect(c['refundAmount'], '120.00');
    expect(c['signaturePath'], 'sig.png');
    expect(c['lat'], 25.28);
    expect(c['lng'], 51.52);
    expect(c['receivedBy'], 'Alya');
    expect(c['otp'], '1234');
  });
}
