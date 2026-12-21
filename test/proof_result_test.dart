import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/widgets/dialogs.dart';

void main() {
  test('ProofResult carries money/split/refund/gps fields', () {
    const r = ProofResult('p.jpg',
        receivedBy: 'John',
        codCollected: true,
        collectedAmount: '200.00',
        paymentMethod: 'fawran',
        paymentSplit: {'cash': '150.00', 'fawran': '50.00'},
        paymentReference: 'FW-9',
        feeUnpaidReason: 'seller_pays',
        refundPaid: true,
        refundAmount: '120.00',
        signaturePath: 'sig.png',
        lat: 25.28,
        lng: 51.52);
    expect(r.photoPath, 'p.jpg');
    expect(r.receivedBy, 'John');
    expect(r.codCollected, true);
    expect(r.collectedAmount, '200.00');
    expect(r.paymentMethod, 'fawran');
    expect(r.paymentSplit, {'cash': '150.00', 'fawran': '50.00'});
    expect(r.paymentReference, 'FW-9');
    expect(r.feeUnpaidReason, 'seller_pays');
    expect(r.refundPaid, true);
    expect(r.refundAmount, '120.00');
    expect(r.signaturePath, 'sig.png');
    expect(r.lat, 25.28);
    expect(r.lng, 51.52);
  });

  test('ProofResult defaults are non-COD', () {
    const r = ProofResult('p.jpg');
    expect(r.codCollected, false);
    expect(r.collectedAmount, isNull);
    expect(r.paymentMethod, isNull);
    expect(r.paymentSplit, isNull);
    expect(r.refundPaid, false);
    expect(r.lat, isNull);
  });
}
