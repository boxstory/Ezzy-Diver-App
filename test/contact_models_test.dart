import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/contact.dart';
import 'package:ezzy_delivery/models/order.dart';

Map<String, dynamic> sampleOrderJson() => {
      'id': 'O1',
      'recipient': {'name': 'Sam', 'phone': '55123456'},
      'dropoff': {'address': 'a', 'city': 'c', 'zip': '1'},
      'pickup': {'address': 'p', 'city': 'c', 'zip': '1'},
      'status': 'in_progress',
      'items': <dynamic>[],
    };

void main() {
  test('ContactAttempt connected reflects duration', () {
    expect(ContactAttempt(startedAt: DateTime(2026), durationSec: 0).connected, isFalse);
    expect(ContactAttempt(startedAt: DateTime(2026), durationSec: 3).connected, isTrue);
  });
  test('ContactAttempt round-trips', () {
    final a = ContactAttempt(startedAt: DateTime.utc(2026, 12, 22, 9, 14, 3), durationSec: 37);
    expect(ContactAttempt.fromJson(a.toJson()).toJson(), a.toJson());
  });
  test('Order round-trips a contact block and null when absent', () {
    final j = sampleOrderJson()
      ..['contact'] = {
        'attempts': 2,
        'lastCallAt': '2026-12-22T09:18:41Z',
        'longestDurationSec': 37,
        'outcome': 'contacted',
        'trackingUnavailable': false
      };
    final o = Order.fromJson(j);
    expect(o.contact!.attempts, 2);
    expect(o.contact!.lastCallAt, DateTime.utc(2026, 12, 22, 9, 18, 41));
    expect(Order.fromJson(o.toJson()).contact!.toJson(), o.contact!.toJson());
    expect(o.copyWith(note: 'x').contact!.attempts, 2);
    expect(Order.fromJson(sampleOrderJson()).contact, isNull);
  });
}
