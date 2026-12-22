import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/contact.dart';
import 'package:ezzy_delivery/services/contact/call_log_source.dart';
import 'package:ezzy_delivery/services/contact/phone_match.dart';

void main() {
  test('normalizePhone strips formatting and 974 to last 8', () {
    expect(normalizePhone('+974 5512 3456'), '55123456');
    expect(normalizePhone('97455123456'), '55123456');
    expect(normalizePhone('55123456'), '55123456');
  });
  test('phonesMatch ignores short/withheld numbers', () {
    expect(phonesMatch('123', '123'), isFalse);
  });
  test('three redials to same number = three attempts', () {
    final t = DateTime.utc(2026,12,22,9,0);
    final anchors = [ContactAnchor(orderId:'O1', number:'55123456', tappedAt:t)];
    final calls = [for (var i=1;i<=3;i++) RawCall(number:'97455123456', date:t.add(Duration(minutes:i)), durationSec:0)];
    final r = matchAttempts(calls: calls, anchors: anchors, watermarkMs: t.millisecondsSinceEpoch);
    expect(r.byOrder['O1']!.length, 3);
  });
  test('watermark prevents double counting on a second pass', () {
    final t = DateTime.utc(2026,12,22,9,0);
    final anchors = [ContactAnchor(orderId:'O1', number:'55123456', tappedAt:t)];
    final calls = [RawCall(number:'55123456', date:t.add(const Duration(minutes:1)), durationSec:12)];
    final first = matchAttempts(calls: calls, anchors: anchors, watermarkMs: t.millisecondsSinceEpoch);
    final second = matchAttempts(calls: calls, anchors: anchors, watermarkMs: first.watermarkMs);
    expect(second.byOrder, isEmpty);
  });
  test('calls to other numbers are ignored', () {
    final t = DateTime.utc(2026,12,22,9,0);
    final anchors = [ContactAnchor(orderId:'O1', number:'55123456', tappedAt:t)];
    final calls = [RawCall(number:'99999999', date:t.add(const Duration(minutes:1)), durationSec:30)];
    expect(matchAttempts(calls: calls, anchors: anchors, watermarkMs: t.millisecondsSinceEpoch).byOrder, isEmpty);
  });
  test('same number two anchors attributes to nearest earlier tap', () {
    final t1 = DateTime.utc(2026,12,22,9,0); final t2 = t1.add(const Duration(hours:1));
    final anchors = [ContactAnchor(orderId:'O1',number:'55123456',tappedAt:t1), ContactAnchor(orderId:'O2',number:'55123456',tappedAt:t2)];
    final calls = [RawCall(number:'55123456', date:t2.add(const Duration(minutes:1)), durationSec:9)];
    final r = matchAttempts(calls: calls, anchors: anchors, watermarkMs: t1.millisecondsSinceEpoch);
    expect(r.byOrder.containsKey('O2'), isTrue);
    expect(r.byOrder.containsKey('O1'), isFalse);
  });
  test('tap with no call yields no attempts', () {
    final t = DateTime.utc(2026,12,22,9,0);
    final anchors = [ContactAnchor(orderId:'O1', number:'55123456', tappedAt:t)];
    expect(matchAttempts(calls: const [], anchors: anchors, watermarkMs: t.millisecondsSinceEpoch).byOrder, isEmpty);
  });
  test('outcomeFor', () {
    expect(outcomeFor([ContactAttempt(startedAt: DateTime(2026), durationSec: 0)]), 'non_reachable');
    expect(outcomeFor([ContactAttempt(startedAt: DateTime(2026), durationSec: 5)]), 'contacted');
  });
}
