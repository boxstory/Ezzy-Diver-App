import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/services/contact/call_log_source.dart';

void main() {
  test('RawCall round-trips', () {
    final c = RawCall(
        number: '55123456', date: DateTime.utc(2026, 12, 22, 9, 14), durationSec: 0);
    expect(RawCall.fromJson(c.toJson()).toJson(), c.toJson());
  });

  test('RawCall serializes date as UTC ISO-8601 and parses it back', () {
    final c = RawCall(
        number: '55123456', date: DateTime.utc(2026, 12, 22, 9, 14), durationSec: 42);
    expect(c.toJson()['date'], '2026-12-22T09:14:00.000Z');
    final back = RawCall.fromJson(c.toJson());
    expect(back.date.isUtc, isTrue);
    expect(back.date, c.date);
    expect(back.durationSec, 42);
  });
}
