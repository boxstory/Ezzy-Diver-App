import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/widgets/dialogs.dart';

void main() {
  test('ProofResult carries COD fields', () {
    const r = ProofResult('p.jpg',
        receivedBy: 'John', codCollected: true, codAmountCollected: 50, paymentMethod: 'cash');
    expect(r.photoPath, 'p.jpg');
    expect(r.receivedBy, 'John');
    expect(r.codCollected, true);
    expect(r.codAmountCollected, 50);
    expect(r.paymentMethod, 'cash');
  });

  test('ProofResult defaults are non-COD', () {
    const r = ProofResult('p.jpg');
    expect(r.codCollected, false);
    expect(r.codAmountCollected, isNull);
    expect(r.paymentMethod, isNull);
  });
}
