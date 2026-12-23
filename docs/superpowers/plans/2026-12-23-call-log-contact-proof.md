# Call-Log Contact Proof Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Capture the duration and count of cellular calls a driver places via an order's Call button and attach them to the order as dispute/SLA evidence, auto-advancing the task to `contacted`/`non_reachable`.

**Architecture:** A pure `PhoneMatch` layer implements number normalization and a window+watermark algorithm that turns raw outgoing call-log entries into per-order attempts counted exactly once. A `ContactTracker` records each Call tap as a persisted anchor and, on app resume, reconciles the call log into attempts, which `OrdersProvider.logContact` records optimistically and queues through the existing `OfflineQueue`. A thin Android-only UI/glue layer supplies the real call-log source, permission, consent, and display.

**Tech Stack:** Flutter/Dart, `provider`, `shared_preferences`, `url_launcher` (existing); new: `call_log`, `permission_handler`. Tests with `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-12-22-call-log-contact-proof-design.md`

## Global Constraints

- Android only. All device behaviour is gated by an injectable `isAndroid` flag defaulting to `Platform.isAndroid`; the iOS build must compile and all tests must pass.
- Native cellular **outgoing** calls only. WhatsApp/VoIP out of scope.
- Number match = digits only, drop a leading `974`, compare the **last 8 digits**; fewer than 8 comparable digits never matches.
- The call log is queried only with `dateFrom = earliest active anchor.tappedAt` — never read an entry older than a Call tap.
- `durationSec > 0` means connected. Each matched entry is counted exactly once via a persisted watermark.
- Contact events go through `OrdersProvider._apply` → `OfflineQueue` (offline-safe, ordered). Every action returns the updated `Order`.
- Attempt lists are stored in queue data and request bodies as JSON strings (SharedPreferences round-trip safety), like `paymentSplit`.
- TDD throughout; commit per task. Update `docs/CHANGELOG.md` alongside code (repo convention).

## Review Focus

- **Permission granted, then revoked before reconcile:** anchors exist but access is now denied → reconcile must report `trackingUnavailable` for those orders and not crash. *(Test in Task 6.)*
- **Call still in progress when the app resumes:** no completed log entry yet → the anchor must survive reconcile (cleared only by expiry, not by a zero-match pass) so the later-completed call is still counted. *(Test in Task 6.)*
- **Contact recorded while offline:** the `'contact'` action stays queued and the optimistic `contacted`/`non_reachable` status still shows. *(Test in Task 5.)*
- **Corrupt/empty persisted anchor or watermark state:** reconcile decodes defensively and returns `[]` rather than throwing (mirrors `OfflineQueue.items`). *(Test in Task 6.)*
- **Order with no `recipientPhone`, or non-Android:** `recordTap` stores no anchor and emits nothing; calling itself is never blocked. *(Test in Task 6.)*
- **Re-sent queued contact action (idempotency):** the backend must dedupe by `startedAt`+order so a retried queued action never double-inserts attempts — called out in the `BACKEND_CHANGES` request (Task 9); the app cannot test it.

---

## File Structure

- Create `lib/models/contact.dart` — `ContactAttempt`, `ContactSummary`.
- Modify `lib/models/order.dart` — `Order.contact` field + JSON/copyWith.
- Create `lib/services/contact/call_log_source.dart` — `RawCall`, abstract `CallLogSource`, `AndroidCallLogSource`.
- Create `lib/services/contact/phone_match.dart` — `ContactAnchor`, normalization, `matchAttempts`, `outcomeFor`.
- Create `lib/services/contact/contact_tracker.dart` — `ContactResult`, `ContactTracker`.
- Modify `lib/services/api_service.dart` + the four implementers — `logContactAttempts`.
- Modify `lib/services/offline_queue.dart` — `'contact'` action.
- Modify `lib/state/orders_provider.dart` — `logContact`.
- Modify `lib/main.dart` — provide `ContactTracker`.
- Modify `lib/widgets/task_widgets.dart` — `handleCallTap` wrapper + consent dialog.
- Modify `lib/widgets/{dialogs,task_card,task_detail_sheet}.dart` — route Call taps; show summary.
- Modify `lib/screens/home_shell.dart` — reconcile on resume.
- Modify `android/app/src/main/AndroidManifest.xml`, `pubspec.yaml`, `docs/BACKEND_CHANGES.md`, `docs/CHANGELOG.md`.

---

### Task 1: Contact models

**Files:**
- Create: `lib/models/contact.dart`
- Modify: `lib/models/order.dart` (`Order.contact` field, `fromJson`, `toJson`, `copyWith`)
- Test: `test/contact_models_test.dart`

**Interfaces:**
- Produces: `ContactAttempt({required DateTime startedAt, required int durationSec})` with `bool get connected`, `Map<String,dynamic> toJson()`, `factory ContactAttempt.fromJson(Map)`. `ContactSummary({required int attempts, DateTime? lastCallAt, required int longestDurationSec, required String outcome, required bool trackingUnavailable})` with `static ContactSummary? fromJson(Object?)` and `toJson()`. `Order.contact` (`ContactSummary?`).

- [ ] **Step 1: Write the failing test**

```dart
test('ContactAttempt connected reflects duration', () {
  expect(ContactAttempt(startedAt: DateTime(2026), durationSec: 0).connected, isFalse);
  expect(ContactAttempt(startedAt: DateTime(2026), durationSec: 3).connected, isTrue);
});
test('ContactAttempt round-trips', () {
  final a = ContactAttempt(startedAt: DateTime.utc(2026,12,22,9,14,3), durationSec: 37);
  expect(ContactAttempt.fromJson(a.toJson()).toJson(), a.toJson());
});
test('Order round-trips a contact block and null when absent', () {
  final j = sampleOrderJson()..['contact'] = {'attempts':2,'lastCallAt':'2026-12-22T09:18:41Z','longestDurationSec':37,'outcome':'contacted','trackingUnavailable':false};
  expect(Order.fromJson(j).contact!.attempts, 2);
  expect(Order.fromJson(sampleOrderJson()).contact, isNull);
});
```

- [ ] **Step 2: Run to verify it fails** — Run: `flutter test test/contact_models_test.dart`. Expected: FAIL (types/field undefined).
- [ ] **Step 3: Implement** `ContactAttempt` and `ContactSummary` in `lib/models/contact.dart`; add `final ContactSummary? contact;` to `Order`, parse `j['contact']` in `fromJson`, emit in `toJson`, carry through `copyWith`. Mirror the nullable pattern used by `info`. Use the existing `_date` helper for `lastCallAt`.
- [ ] **Step 4: Run to verify it passes** — Run: `flutter test test/contact_models_test.dart`. Expected: PASS.
- [ ] **Step 5: Commit** — `git add lib/models/contact.dart lib/models/order.dart test/contact_models_test.dart && git commit -m "feat(contact): contact attempt + summary models"`

---

### Task 2: Call-log source interface + raw/anchor data types

**Files:**
- Create: `lib/services/contact/call_log_source.dart`
- Test: `test/contact/call_log_source_test.dart`

**Interfaces:**
- Produces: `class RawCall({required String number, required DateTime date, required int durationSec})` with `toJson`/`fromJson`. `abstract class CallLogSource { Future<bool> ensureAccess(); Future<List<RawCall>> outgoingSince(DateTime from); }`. (`AndroidCallLogSource` is implemented in Task 7.)

- [ ] **Step 1: Write the failing test** — `RawCall` JSON round-trip.

```dart
test('RawCall round-trips', () {
  final c = RawCall(number: '55123456', date: DateTime.utc(2026,12,22,9,14), durationSec: 0);
  expect(RawCall.fromJson(c.toJson()).toJson(), c.toJson());
});
```

- [ ] **Step 2: Run to verify it fails** — `flutter test test/contact/call_log_source_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement** `RawCall` (plain data + JSON) and the abstract `CallLogSource` in `lib/services/contact/call_log_source.dart`.
- [ ] **Step 4: Run to verify it passes.**
- [ ] **Step 5: Commit** — `git commit -m "feat(contact): CallLogSource interface and RawCall"`

---

### Task 3: PhoneMatch — normalization, window+watermark, outcome

**Files:**
- Create: `lib/services/contact/phone_match.dart`
- Test: `test/contact/phone_match_test.dart`

**Interfaces:**
- Consumes: `RawCall` (Task 2).
- Produces: `class ContactAnchor({required String orderId, required String number, required DateTime tappedAt})` with JSON. `String normalizePhone(String raw)`. `bool phonesMatch(String a, String b)`. `({Map<String,List<ContactAttempt>> byOrder, int watermarkMs}) matchAttempts({required List<RawCall> calls, required List<ContactAnchor> anchors, required int watermarkMs})`. `String outcomeFor(List<ContactAttempt> attempts)`.

Algorithm for `matchAttempts` (the one part the signature doesn't determine): keep a call iff its number matches some anchor (last-8), `call.date.millisecondsSinceEpoch >= anchor.tappedAt` for that anchor, and `> watermarkMs`; attribute it to the matching anchor with the greatest `tappedAt <= call.date`; group by `orderId` as `ContactAttempt(startedAt: call.date, durationSec: call.durationSec)`; `watermarkMs` out = max of input and every kept call's epoch-ms. `outcomeFor` = `'contacted'` if any `connected` else `'non_reachable'`.

- [ ] **Step 1: Write the failing tests**

```dart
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
```

- [ ] **Step 2: Run to verify it fails** — `flutter test test/contact/phone_match_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement** `phone_match.dart` per the algorithm above.
- [ ] **Step 4: Run to verify it passes.**
- [ ] **Step 5: Commit** — `git commit -m "feat(contact): phone matching and attempt window algorithm"`

---

### Task 4: API method + offline-queue action

**Files:**
- Modify: `lib/services/api_service.dart` (add to abstract), `lib/services/mock_api_service.dart`, `lib/services/rest_api_service.dart`, `lib/services/ezzy_api_service.dart`, `lib/services/hybrid_api_service.dart`
- Modify: `lib/services/offline_queue.dart` (`PendingAction.run` + the `type` doc comment)
- Test: `test/contact/contact_api_test.dart`

**Interfaces:**
- Consumes: `ContactAttempt` (Task 1).
- Produces: `Future<Order> logContactAttempts(String orderId, List<ContactAttempt> attempts, {required String outcome, required bool trackingUnavailable})` on `ApiService`. Offline-queue action `type == 'contact'` with `data = {'attempts': <json string>, 'outcome': String, 'trackingUnavailable': bool}`.

- [ ] **Step 1: Write the failing tests**

```dart
test('Mock logContactAttempts sets contact summary and status', () async {
  final api = MockApiService();
  final o = (await api.getOrders()).orders.first;
  final updated = await api.logContactAttempts(o.id,
      [ContactAttempt(startedAt: DateTime.utc(2026,12,22,9), durationSec: 20)],
      outcome: 'contacted', trackingUnavailable: false);
  expect(updated.contact!.attempts, 1);
  expect(updated.contact!.outcome, 'contacted');
});
test("offline queue 'contact' action dispatches to api", () async {
  final api = _CapturingApi();                       // records the logContactAttempts call
  final a = PendingAction('1','O1','contact',
    {'attempts': jsonEncode([{'startedAt':'2026-12-22T09:00:00Z','durationSec':0}]),
     'outcome':'non_reachable','trackingUnavailable':false}, DateTime.now());
  await a.run(api);
  expect(api.lastOutcome, 'non_reachable');
  expect(api.lastAttempts.single.durationSec, 0);
});
```

- [ ] **Step 2: Run to verify it fails** — `flutter test test/contact/contact_api_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement.** Add the abstract method (doc comment: append-only; server sets task status from `outcome`; returns the updated order). `RestApiService`: `_order(await _send('POST', 'orders/${Uri.encodeComponent(orderId)}/contact', body: {'attempts': attempts.map((a)=>a.toJson()).toList(), 'outcome': outcome, 'trackingUnavailable': trackingUnavailable}))`. `MockApiService`: set `info.withStatus(outcome)` when `outcome` is `contacted`/`non_reachable` and `info != null`, and attach a `ContactSummary` (attempts count, lastCallAt = latest startedAt, longestDurationSec = max, the given outcome/flag). Add the delegating/override in `Ezzy` and `Hybrid` following their existing per-method pattern (the analyzer flags each missing implementer). In `offline_queue.dart` add the `'contact'` case decoding `attempts` with `jsonDecode` → `ContactAttempt.fromJson`, and extend the `type` comment.
- [ ] **Step 4: Run to verify it passes.**
- [ ] **Step 5: Commit** — `git commit -m "feat(contact): logContactAttempts api + queued contact action"`

---

### Task 5: OrdersProvider.logContact

**Files:**
- Modify: `lib/state/orders_provider.dart`
- Test: `test/contact/orders_provider_contact_test.dart`

**Interfaces:**
- Consumes: `_apply` (existing), `logContactAttempts` (Task 4), `ContactAttempt` (Task 1).
- Produces: `Future<void> logContact(String orderId, List<ContactAttempt> attempts, {required String outcome, required bool trackingUnavailable})`.

Builds the optimistic order: when `outcome` is `contacted`/`non_reachable` and `info != null`, `o.copyWith(info: o.info!.withStatus(outcome))`; otherwise `o` unchanged. Then `_apply(orderId, 'contact', {'attempts': jsonEncode(attempts.map((a)=>a.toJson()).toList()), 'outcome': outcome, 'trackingUnavailable': trackingUnavailable}, optimistic)`.

- [ ] **Step 1: Write the failing tests** (fake `ApiService`, `SharedPreferences.setMockInitialValues({})`)

```dart
test('logContact sets optimistic status and dispatches', () async {
  final api = _FakeApi();                            // returns the order, records the call
  final p = OrdersProvider(api, OfflineQueue());
  await p.fetch();
  final id = p.orders.first.id;
  await p.logContact(id, [ContactAttempt(startedAt: DateTime.now(), durationSec: 8)],
      outcome: 'contacted', trackingUnavailable: false);
  expect(p.orders.firstWhere((o)=>o.id==id).info?.taskStatus, 'contacted');
  expect(api.contactCalls, 1);
});
test('offline contact stays queued with optimistic status', () async {
  final api = _OfflineApi();                         // throws retryable ApiException
  final p = OrdersProvider(api, OfflineQueue());
  await p.fetch();                                   // seeds from cache/fake
  final id = p.orders.first.id;
  await p.logContact(id, [ContactAttempt(startedAt: DateTime.now(), durationSec: 0)],
      outcome: 'non_reachable', trackingUnavailable: false);
  expect(p.pendingCount, greaterThan(0));
  expect(p.orders.firstWhere((o)=>o.id==id).info?.taskStatus, 'non_reachable');
});
```

- [ ] **Step 2: Run to verify it fails.** Expected: FAIL.
- [ ] **Step 3: Implement** `logContact` per the interface note.
- [ ] **Step 4: Run to verify it passes.**
- [ ] **Step 5: Commit** — `git commit -m "feat(contact): OrdersProvider.logContact optimistic + queued"`

---

### Task 6: ContactTracker (record + reconcile)

**Files:**
- Create: `lib/services/contact/contact_tracker.dart`
- Test: `test/contact/contact_tracker_test.dart`

**Interfaces:**
- Consumes: `CallLogSource` (Task 2), `PhoneMatch` (Task 3), `ContactAttempt` (Task 1).
- Produces: `class ContactResult({required String orderId, required List<ContactAttempt> attempts, required String outcome, required bool trackingUnavailable})`. `class ContactTracker({required CallLogSource source, bool isAndroid = <Platform.isAndroid>, Duration anchorTtl = const Duration(hours: 12)})` with `Future<void> recordTap({required String orderId, required String? phone, required bool accessGranted, DateTime? now})` and `Future<List<ContactResult>> reconcile()`. State persisted in SharedPreferences keys `ezzy_contact_anchors`, `ezzy_contact_watermark`, `ezzy_contact_untracked`.

Behaviour the signatures don't fix:
- `recordTap`: return early if `!isAndroid` or `phone` null/empty. If `!accessGranted`, add `orderId` to the untracked set. Else append a `ContactAnchor(orderId, normalizePhone(phone), now ?? DateTime.now())`. Persist. Decode defensively (bad JSON → treat as empty), mirroring `OfflineQueue.items`.
- `reconcile`: return `[]` if `!isAndroid`. Load state defensively. Drop anchors older than `anchorTtl`. Emit one `ContactResult(orderId, [], 'none', true)` per untracked orderId, then clear the untracked set. If no anchors remain, persist and return. `if (!await source.ensureAccess())` → emit `(orderId, [], 'none', true)` for each distinct anchor orderId, clear anchors, persist, return. Else `calls = await source.outgoingSince(earliest anchor.tappedAt)`; `matchAttempts(...)`; one `ContactResult(orderId, attempts, outcomeFor(attempts), false)` per entry in `byOrder`; advance+persist watermark; keep non-expired anchors (watermark guarantees exactly-once); persist. Anchors are **not** cleared on a zero-match pass.

- [ ] **Step 1: Write the failing tests** (`SharedPreferences.setMockInitialValues({})`, a `FakeCallLogSource` with settable `access` and `calls`, `isAndroid: true`)

```dart
test('recordTap stores an anchor when access granted', () async {
  final t = ContactTracker(source: FakeCallLogSource(), isAndroid: true);
  await t.recordTap(orderId: 'O1', phone: '+97455123456', accessGranted: true, now: DateTime.utc(2026,12,22,9));
  final fake = FakeCallLogSource()..calls = [RawCall(number:'55123456', date: DateTime.utc(2026,12,22,9,1), durationSec: 15)];
  final t2 = ContactTracker(source: fake, isAndroid: true);
  final res = await t2.reconcile();
  expect(res.single.orderId, 'O1');
  expect(res.single.outcome, 'contacted');
});
test('watermark dedupes across two reconciles', () async {
  final fake = FakeCallLogSource()..calls = [RawCall(number:'55123456', date: DateTime.utc(2026,12,22,9,1), durationSec: 5)];
  final t = ContactTracker(source: fake, isAndroid: true);
  await t.recordTap(orderId:'O1', phone:'55123456', accessGranted:true, now: DateTime.utc(2026,12,22,9));
  expect((await t.reconcile()).length, 1);
  expect((await t.reconcile()), isEmpty);            // same call, second pass
});
test('call-in-progress on first resume is caught on the next', () async {
  final fake = FakeCallLogSource()..calls = const [];
  final t = ContactTracker(source: fake, isAndroid: true);
  await t.recordTap(orderId:'O1', phone:'55123456', accessGranted:true, now: DateTime.utc(2026,12,22,9));
  expect(await t.reconcile(), isEmpty);              // no completed entry yet, anchor kept
  fake.calls = [RawCall(number:'55123456', date: DateTime.utc(2026,12,22,9,2), durationSec: 11)];
  expect((await t.reconcile()).single.outcome, 'contacted');
});
test('permission revoked after grant reports trackingUnavailable', () async {
  final fake = FakeCallLogSource()..access = false;
  final t = ContactTracker(source: fake, isAndroid: true);
  await t.recordTap(orderId:'O1', phone:'55123456', accessGranted:true, now: DateTime.utc(2026,12,22,9));
  final r = await t.reconcile();
  expect(r.single.trackingUnavailable, isTrue);
  expect(r.single.outcome, 'none');
});
test('denied tap emits one trackingUnavailable result', () async {
  final t = ContactTracker(source: FakeCallLogSource(), isAndroid: true);
  await t.recordTap(orderId:'O1', phone:'55123456', accessGranted:false);
  final r = await t.reconcile();
  expect(r.single.trackingUnavailable, isTrue);
  expect(await t.reconcile(), isEmpty);              // not re-emitted
});
test('no recipient phone / non-android stores nothing', () async {
  final ios = ContactTracker(source: FakeCallLogSource(), isAndroid: false);
  await ios.recordTap(orderId:'O1', phone:'55123456', accessGranted:true);
  expect(await ios.reconcile(), isEmpty);
  final noPhone = ContactTracker(source: FakeCallLogSource()..calls=[RawCall(number:'55123456',date:DateTime.now(),durationSec:5)], isAndroid: true);
  await noPhone.recordTap(orderId:'O1', phone:'', accessGranted:true);
  expect(await noPhone.reconcile(), isEmpty);
});
test('corrupt persisted state does not throw', () async {
  SharedPreferences.setMockInitialValues({'ezzy_contact_anchors':'{not json','ezzy_contact_watermark':'nan'});
  final t = ContactTracker(source: FakeCallLogSource(), isAndroid: true);
  expect(await t.reconcile(), isEmpty);
});
```

- [ ] **Step 2: Run to verify it fails** — `flutter test test/contact/contact_tracker_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement** `contact_tracker.dart` per the behaviour notes.
- [ ] **Step 4: Run to verify it passes.**
- [ ] **Step 5: Commit** — `git commit -m "feat(contact): ContactTracker record + reconcile"`

---

### Task 7: Android glue, permission, consent, wiring, resume

**Files:**
- Modify: `pubspec.yaml` (add `call_log`, `permission_handler`), `android/app/src/main/AndroidManifest.xml` (`READ_CALL_LOG`)
- Create: `AndroidCallLogSource` in `lib/services/contact/call_log_source.dart`
- Modify: `lib/widgets/task_widgets.dart` (`handleCallTap` + consent dialog), `lib/widgets/dialogs.dart:848`, `lib/widgets/task_card.dart:55`, `lib/widgets/task_detail_sheet.dart:124` (route Call taps), `lib/main.dart` (provide `ContactTracker`), `lib/screens/home_shell.dart` (reconcile on `resumed`)
- Test: `test/contact/consent_dialog_test.dart`

**Interfaces:**
- Consumes: `ContactTracker` (Task 6), `OrdersProvider.logContact` (Task 5), `callPhone` (existing).
- Produces: `Future<void> handleCallTap(BuildContext, Order)` — the single entry point the three Call buttons call.

Behaviour: `handleCallTap` always ends by calling `callPhone(order.recipientPhone!)`. On Android with a non-empty phone, before launching: if permission not yet granted, show the one-time rationale dialog (exact copy from spec §7), request `READ_CALL_LOG` (via `permission_handler`/the `call_log` plugin — verify which actually grants `READ_CALL_LOG` on the target Android version), then `tracker.recordTap(orderId: order.id, phone: order.recipientPhone, accessGranted: <granted>)`. `AndroidCallLogSource.ensureAccess` performs the same permission check; `outgoingSince` queries `call_log` filtered to outgoing + `dateFrom`. `home_shell` `didChangeAppLifecycleState(resumed)` calls `final results = await tracker.reconcile();` then for each `results` calls `ordersProvider.logContact(r.orderId, r.attempts, outcome: r.outcome, trackingUnavailable: r.trackingUnavailable)`. `main.dart` adds `Provider<ContactTracker>(create: (_) => ContactTracker(source: AndroidCallLogSource()))`.

- [ ] **Step 1: Write the failing test** — a widget test that pumps the consent dialog and asserts its copy renders and a tap resolves it (the permission request itself is mocked/guarded). Keep it minimal; the plugin glue is verified by analyze+build, not unit tests.
- [ ] **Step 2: Run to verify it fails.**
- [ ] **Step 3: Implement** deps, manifest permission, `AndroidCallLogSource`, `handleCallTap` + dialog, provider, the three call-site swaps, and the resume hook.
- [ ] **Step 4: Verify** — Run: `flutter analyze` (no new issues) and `flutter test` (whole suite green). Build check: `flutter build apk --debug`.
- [ ] **Step 5: Commit** — `git commit -m "feat(contact): android call-log source, consent, wiring, resume reconcile"`

---

### Task 8: Show the contact summary on the order

**Files:**
- Modify: `lib/widgets/task_card.dart`, `lib/widgets/task_detail_sheet.dart`
- Test: `test/contact/contact_summary_display_test.dart`

**Interfaces:**
- Consumes: `Order.contact` (Task 1).

Shows, when `order.contact != null`, a compact line: attempts count, last-call time, longest duration, and a muted "call tracking was off" note when `trackingUnavailable`. Follows existing `MiniLabel`/`CalloutBlock` styling.

- [ ] **Step 1: Write the failing test** — pump the detail sheet with an order whose `contact` has `attempts: 3, outcome: non_reachable`; expect the attempts text present; pump one with `contact == null`; expect it absent.
- [ ] **Step 2: Run to verify it fails.**
- [ ] **Step 3: Implement** the summary widget in both surfaces.
- [ ] **Step 4: Run to verify it passes** — `flutter test test/contact/contact_summary_display_test.dart`.
- [ ] **Step 5: Commit** — `git commit -m "feat(contact): show contact attempt summary on order"`

---

### Task 9: Backend request + changelog

**Files:**
- Modify: `docs/BACKEND_CHANGES.md`, `docs/CHANGELOG.md`

- [ ] **Step 1: Add** a `BACKEND_CHANGES.md` row/section requesting `POST orders/<orderId>/contact` (order-action convention, matching `/status`, `/fail`): append-only attempts `[{startedAt, durationSec}]` + `outcome` + `trackingUnavailable`; **idempotent by `startedAt`+order** (no double-insert on a retried queued action); server sets `task_status` to `outcome` when valid (`contacted` sticky-positive, never over a terminal status); response is the updated order JSON including a `contact` block `{attempts, lastCallAt, longestDurationSec, outcome, trackingUnavailable}`. Note the driver-facing rationale.
- [ ] **Step 2: Update** `docs/CHANGELOG.md` with the call-log contact-proof feature (Android-only, dispute evidence, auto contacted/non_reachable).
- [ ] **Step 3: Commit** — `git commit -m "docs(contact): backend contact-log request + changelog"`

---

## Notes for the executor

- `_CapturingApi`/`_FakeApi`/`_OfflineApi`/`FakeCallLogSource` are small test doubles defined in the test files; `_FakeApi` can `extend MockApiService` and override only `logContactAttempts`/`getOrders` to keep it short.
- Do not clear anchors on a zero-match reconcile — the watermark, not anchor removal, guarantees exactly-once counting; anchors expire by `anchorTtl` only.
- Keep every new device-touching path behind the injectable `isAndroid` flag so the suite runs on the host and the iOS build stays green.
