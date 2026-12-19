import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';

void main() {
  test('mock addProofOfDelivery accepts COD args and returns delivered', () async {
    final api = MockApiService();
    final o = await api.addProofOfDelivery(
      'ORD-001',
      File('x.jpg'),
      codCollected: true,
      codAmountCollected: 50,
      paymentMethod: 'cash',
    );
    expect(o.status, OrderStatus.delivered);
  });
}
