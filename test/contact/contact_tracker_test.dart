import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/services/contact/call_log_source.dart';
import 'package:ezzy_delivery/services/contact/contact_tracker.dart';

class FakeCallLogSource implements CallLogSource {
  bool access = true;
  List<RawCall> calls = [];
  @override
  Future<bool> ensureAccess() async => access;
  @override
  Future<List<RawCall>> outgoingSince(DateTime from) async => calls;
}

// Fixed 2026-12-22 fixtures would expire against the real clock under the
// default 12h TTL, so tests use an effectively unbounded TTL.
const _forever = Duration(days: 36500);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('recordTap stores an anchor when access granted', () async {
    final t = ContactTracker(source: FakeCallLogSource(), isAndroid: true, anchorTtl: _forever);
    await t.recordTap(orderId: 'O1', phone: '+97455123456', accessGranted: true, now: DateTime.utc(2026,12,22,9));
    final fake = FakeCallLogSource()..calls = [RawCall(number:'55123456', date: DateTime.utc(2026,12,22,9,1), durationSec: 15)];
    final t2 = ContactTracker(source: fake, isAndroid: true, anchorTtl: _forever);
    final res = await t2.reconcile();
    expect(res.single.orderId, 'O1');
    expect(res.single.outcome, 'contacted');
  });
  test('watermark dedupes across two reconciles', () async {
    final fake = FakeCallLogSource()..calls = [RawCall(number:'55123456', date: DateTime.utc(2026,12,22,9,1), durationSec: 5)];
    final t = ContactTracker(source: fake, isAndroid: true, anchorTtl: _forever);
    await t.recordTap(orderId:'O1', phone:'55123456', accessGranted:true, now: DateTime.utc(2026,12,22,9));
    expect((await t.reconcile()).length, 1);
    expect((await t.reconcile()), isEmpty);
  });
  test('call-in-progress on first resume is caught on the next', () async {
    final fake = FakeCallLogSource()..calls = const [];
    final t = ContactTracker(source: fake, isAndroid: true, anchorTtl: _forever);
    await t.recordTap(orderId:'O1', phone:'55123456', accessGranted:true, now: DateTime.utc(2026,12,22,9));
    expect(await t.reconcile(), isEmpty);
    fake.calls = [RawCall(number:'55123456', date: DateTime.utc(2026,12,22,9,2), durationSec: 11)];
    expect((await t.reconcile()).single.outcome, 'contacted');
  });
  test('permission revoked after grant reports trackingUnavailable', () async {
    final fake = FakeCallLogSource()..access = false;
    final t = ContactTracker(source: fake, isAndroid: true, anchorTtl: _forever);
    await t.recordTap(orderId:'O1', phone:'55123456', accessGranted:true, now: DateTime.utc(2026,12,22,9));
    final r = await t.reconcile();
    expect(r.single.trackingUnavailable, isTrue);
    expect(r.single.outcome, 'none');
  });
  test('denied tap emits one trackingUnavailable result', () async {
    final t = ContactTracker(source: FakeCallLogSource(), isAndroid: true, anchorTtl: _forever);
    await t.recordTap(orderId:'O1', phone:'55123456', accessGranted:false);
    final r = await t.reconcile();
    expect(r.single.trackingUnavailable, isTrue);
    expect(await t.reconcile(), isEmpty);
  });
  test('no recipient phone / non-android stores nothing', () async {
    final matching = RawCall(number:'55123456', date: DateTime.now(), durationSec: 5);
    final p = await SharedPreferences.getInstance();
    final ios = ContactTracker(source: FakeCallLogSource()..calls=[matching], isAndroid: false, anchorTtl: _forever);
    await ios.recordTap(orderId:'O1', phone:'55123456', accessGranted:true);
    expect(p.getString('ezzy_contact_anchors'), isNull);
    expect(await ios.reconcile(), isEmpty);
    final noPhone = ContactTracker(source: FakeCallLogSource()..calls=[matching], isAndroid: true, anchorTtl: _forever);
    await noPhone.recordTap(orderId:'O1', phone:'', accessGranted:true);
    expect(p.getString('ezzy_contact_anchors'), isNull);
    expect(await noPhone.reconcile(), isEmpty);
  });
  test('corrupt persisted state does not throw', () async {
    SharedPreferences.setMockInitialValues({'ezzy_contact_anchors':'{not json','ezzy_contact_watermark':'nan'});
    final t = ContactTracker(source: FakeCallLogSource(), isAndroid: true, anchorTtl: _forever);
    expect(await t.reconcile(), isEmpty);
  });
}
