import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/config/settle_methods.dart';

void main() {
  test('only the confirmed methods can be chosen', () {
    expect(kEnabledSettleMethods, ['cash', 'fawran', 'bank']);
    expect(kEnabledSplitMethods, ['cash', 'fawran']);
  });

  test('every method the server may report has a name, enabled or not', () {
    expect(kMethodNames, {
      'cash': 'Cash',
      'pos': 'Card / POS',
      'card': 'Card / POS',
      'fawran': 'Fawran',
      'link': 'Payment link',
      'bank': 'Bank transfer',
      'atm': 'ATM deposit',
    });
  });
}
