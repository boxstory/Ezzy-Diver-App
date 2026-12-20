# Driver App ↔ Backend Integration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the EZZY Flutter driver app record money at the door (COD amount, payment method, split, reference, unpaid-fee reason, refunds), capture failure reason codes / photos / GPS, surface the backend's own 4xx messages, and fix login + wire details — all additively, against the existing `EzzyApiService` (`DeliveryTask`, DRF Token, trailing-slash paths).

**Architecture:** Additive change on the running app. New money is modelled as **decimal strings** (`Collect`/`Refund` value objects on `Order`), never floats. All new wire fields are mapped in one place — `lib/services/ezzy_api_service.dart` + `lib/models/task_mapper.dart` — so a wrong backend field name is a one-file fix. The `ApiService` interface gains optional parameters, so `MockApiService`, `RestApiService`, and the offline queue all move together. No Phase 2/3 feature is removed.

**Tech Stack:** Flutter/Dart, `provider`, `http` (multipart), `image_picker`, `geolocator`, `url_launcher`, `shared_preferences`; tests with `flutter_test`.

**Spec:** [2026-12-20-driver-app-changes-spec.md](2026-12-20-driver-app-changes-spec.md) (and the base contract in [../../BACKEND_TODO.md](../../BACKEND_TODO.md))

## Global Constraints

- Currency is **QAR**. Money amounts are **2-decimal-place strings** (e.g. `"250.00"`). Never parse an authoritative amount into a `double`/`int` for display or for sending back. Display via `qar()` / `amount2()` in `lib/widgets/fmt.dart`.
- `paymentMethod` ∈ `{cash, pos, fawran}`.
- `feeUnpaidReason` ∈ `{seller_pays, customer_refused}`.
- `reasonCode` ∈ `{customer_not_home, address_not_found, customer_refused, customer_unreachable, vehicle_issue, wrong_address, customer_requested_reschedule, cod_amount_dispute, other}`.
- `paymentSplit` keys are payment methods; its values must sum to `collectedAmount`.
- `collectedAmount` may be **less** than `collect.amount` (partial payment); the server caps it at 110% of COD and returns 422 otherwise — the app shows that message, it does not re-implement the cap.
- Forgot-password URL (verbatim): `https://ezzydelivery.qa/password/reset/request/`.
- Every outgoing timestamp carries `Z` or an offset (use `DateTime.toUtc().toIso8601String()`).
- **Additive only.** Keep every Phase 2/3 feature and every existing `ApiService` method. Spec Section 4 is stale for this repo — do not act on it.
- Keep **trailing-slash** paths and **DRF Token** auth in `EzzyApiService` (see Assumptions) — this overrides the spec's Section 3 "no trailing slash" line, which does not apply to this Django backend.

## Review Focus

- **Partial COD** (`collectedAmount` < `collect.amount`): the app must allow it and send it; the delivery still completes. — Task 3.
- **Split that doesn't balance** (`paymentSplit` values ≠ `collectedAmount`): the dialog must block Save locally with a clear message, before any request. — Task 3.
- **Offline COD deliver**: a queued `deliver` action must serialize and replay every payment/refund/signature/gps field unchanged after a cold start. — Task 2.
- **403 / 409 on an order**: the order is removed from the local list, a refresh is triggered, and the **server's** message is shown (not a generic one). — Task 7.
- **Odd money strings from the server** (`"250"`, `"250.000"`, `""`, non-numeric): display must not crash and must not silently mis-round the authoritative value. — Task 1.

---

## Assumptions (verify with backend; each is isolated to one file)

These are the wire names the plan assumes for the EZZY `DeliveryTask` backend. If the real backend differs, fix only `ezzy_api_service.dart` / `task_mapper.dart`:

- Read (`GET driver/tasks/` + task detail): `cod_amount`, `delivery_fee`, `total_collectable` (→ `collect`), `refund_amount` (→ `refund`), `office_note`/`driver_note` (→ `note`), `customer_city`/`customer_zone` (→ city/zip). When only `cod_amount` is present, `collect.amount = collect.cod = cod_amount`, `fee = "0.00"`.
- Write (`POST driver/tasks/{id}/complete/`, multipart): `cod_amount_collected` (= `collectedAmount`), `payment_method`, `payment_split` (JSON), `payment_reference`, `fee_unpaid_reason`, `refund_paid`, `refund_amount`, `latitude`, `longitude`, `signature` (file), plus existing `cod_collected`, `notes`, `photo`.
- Fail (`POST driver/tasks/{id}/complete/` with `status=failed`): `reason_code`, `notes` (= free-text reason), `latitude`, `longitude`, `photo` (file).
- **Open questions (do not block; raise with backend):** (a) `postpone` has no `DeliveryTask` endpoint — `EzzyApiService.postponeOrder` currently throws; left as-is unless the backend adds one. (b) Trailing-slash vs the spec's "no slash". (c) Whether the server returns the rich `collect` object or only `cod_amount`.

---

### Task 1: `Order` money model (`Collect`, `Refund`, `note`)

**Files:**
- Modify: `lib/models/order.dart` (add value objects + fields + JSON + copyWith)
- Modify: `lib/models/task_mapper.dart:37-66` (populate the new fields)
- Test: `test/order_test.dart`, `test/task_mapper_test.dart`

**Interfaces:**
- Produces:
  - `class Collect { final String amount, cod, fee, currency; const Collect({...}); static Collect? fromJson(Object?); Map<String,dynamic> toJson(); }`
  - `class Refund { final String amount, currency; const Refund({...}); static Refund? fromJson(Object?); Map<String,dynamic> toJson(); }`
  - `Order` gains `final Collect? collect; final Refund? refund; final String? note;` (all optional, added to constructor, `copyWith`, `fromJson`, `toJson`). Existing `codAmount`/`paymentMethod` stay.
  - `bool get hasCollect => collect != null;`

- [ ] **Step 1: Write the failing tests**

```dart
test('Collect.fromJson reads decimal strings and survives round-trip', () {
  final c = Collect.fromJson({'amount': '250.00', 'cod': '250.00', 'fee': '0.00', 'currency': 'QAR'})!;
  expect(c.amount, '250.00');
  expect(Collect.fromJson(c.toJson())!.fee, '0.00');
});
test('Order round-trips collect/refund/note losslessly', () {
  final o = Order.fromJson(sampleOrderJsonWithCollect); // includes collect, refund, note
  final back = Order.fromJson(o.toJson());
  expect(back.collect!.amount, o.collect!.amount);
  expect(back.refund!.amount, o.refund!.amount);
  expect(back.note, o.note);
});
test('Collect handles odd money strings without crashing', () {
  expect(Collect.fromJson({'amount': '250', 'cod': '', 'fee': 'x', 'currency': 'QAR'})!.amount, '250');
  expect(Collect.fromJson(null), isNull);
});
```

- [ ] **Step 2: Run to verify they fail** — `flutter test test/order_test.dart` → FAIL (`Collect` undefined).
- [ ] **Step 3: Implement** `Collect`, `Refund` (using `jmoney`/`jstr` from `lib/models/json_utils.dart` for coercion, defaulting `currency` to `"QAR"`, `fee` to `"0.00"`), add the three fields to `Order` (constructor, `copyWith`, `fromJson` reading `j['collect']`/`j['refund']`/`j['note']`, `toJson` writing them).
- [ ] **Step 4: Map in `task_mapper`** — in `taskToOrder`, build `collect` from `cod_amount`/`delivery_fee`/`total_collectable` (fallback: `collect = cod_amount>0 ? Collect(amount:cod, cod:cod, fee:"0.00") : null`), `refund` from `refund_amount`, `note` from `office_note`/`driver_note`, and set `city`/`zipCode` from `customer_city`/`customer_zone` when present.
- [ ] **Step 5: Run** — `flutter test test/order_test.dart test/task_mapper_test.dart` → PASS.
- [ ] **Step 6: Commit** — `feat(order): add collect/refund/note decimal-string money model`

---

### Task 2: Proof write path end-to-end (service + queue + mock + rest)

**Files:**
- Modify: `lib/services/api_service.dart:34-40` (interface), `lib/widgets/dialogs.dart:6-24` (`ProofResult`) + its construction site `dialogs.dart:143-148` (minimal compile fix)
- Modify: `lib/widgets/task_card.dart:127-132` (deliver call site — keep it compiling)
- Modify: `lib/services/ezzy_api_service.dart:122-142`, `lib/services/mock_api_service.dart:74-88`, `lib/services/rest_api_service.dart:~105`
- Modify: `lib/services/offline_queue.dart:30-35`, `lib/state/orders_provider.dart:167-188`
- Test: `test/proof_result_test.dart`, `test/ezzy_api_service_test.dart`, `test/mock_cod_test.dart`

**Interfaces:**
- Produces — new `addProofOfDelivery` signature (replaces `int? codAmountCollected` with string + new optionals):
```dart
Future<Order> addProofOfDelivery(String orderId, File photo, {
  String? receivedBy, String? otp,
  bool codCollected = false,
  String? collectedAmount,            // decimal string
  String? paymentMethod,              // cash|pos|fawran
  Map<String, String>? paymentSplit,
  String? paymentReference,
  String? feeUnpaidReason,            // seller_pays|customer_refused
  bool refundPaid = false,
  String? refundAmount,               // decimal string
  String? signaturePath,
  double? lat, double? lng,
});
```
- `ProofResult` gains the same fields (`collectedAmount` string replaces `codAmountCollected` int; add `paymentSplit`, `paymentReference`, `feeUnpaidReason`, `refundPaid`, `refundAmount`, `signaturePath`, `lat`, `lng`).
- `OrdersProvider.deliver` mirrors the new named params and stores them in the queue `data` map.
- `PendingAction.run` for `'deliver'` reads every field back from `data` (strings/bool/doubles), reconstructing `paymentSplit` from a JSON string.

- [ ] **Step 1: Write failing tests**

```dart
test('EzzyApiService.complete sends payment+refund+gps multipart fields', () async {
  // fake http.Client captures the MultipartRequest fields
  await service.addProofOfDelivery('T1', photo,
    codCollected: true, collectedAmount: '200.00', paymentMethod: 'fawran',
    paymentSplit: {'cash':'150.00','fawran':'50.00'}, paymentReference: 'FW-9',
    feeUnpaidReason: 'seller_pays', refundPaid: true, refundAmount: '120.00',
    lat: 25.28, lng: 51.52);
  expect(captured.fields['cod_amount_collected'], '200.00');
  expect(captured.fields['payment_method'], 'fawran');
  expect(jsonDecode(captured.fields['payment_split']), {'cash':'150.00','fawran':'50.00'});
  expect(captured.fields['payment_reference'], 'FW-9');
  expect(captured.fields['fee_unpaid_reason'], 'seller_pays');
  expect(captured.fields['refund_paid'], 'true');
  expect(captured.fields['refund_amount'], '120.00');
  expect(captured.fields['latitude'], '25.28');
});
test('deliver action serializes and replays every field after reload', () async {
  // enqueue via OrdersProvider.deliver with all fields, reload OfflineQueue from prefs,
  // run against a capturing ApiService, assert all fields identical.
});
```

- [ ] **Step 2: Run** → FAIL (named params don't exist).
- [ ] **Step 3: Implement** the interface change, then update each implementor: `EzzyApiService` adds the fields to the `complete/` multipart `fields` (and the `signature` file when `signaturePath != null`, via the existing `_sendMultipartFiles` pattern); `MockApiService` records them on the order; `RestApiService` mirrors the field names from `BACKEND_TODO.md`. Update `ProofResult`, `OrdersProvider.deliver`, and `PendingAction` `toJson`/`run` (store `paymentSplit` as `jsonEncode`). To keep the app compiling before Task 3, make the **minimal** edit to `_ProofDialog`'s `ProofResult(...)` construction (map the existing amount field to `collectedAmount` as a string) and to the `task_card` deliver call site (pass the new `ProofResult` fields through) — the full dialog UI is Task 3.
- [ ] **Step 4: Run** — `flutter test test/proof_result_test.dart test/ezzy_api_service_test.dart test/mock_cod_test.dart` → PASS.
- [ ] **Step 5: Commit** — `feat(proof): record collectedAmount/method/split/reference/fee/refund/signature/gps`

---

### Task 3: Proof dialog UI (money at the door)

**Files:**
- Modify: `lib/widgets/dialogs.dart:28-154` (`_ProofDialog`)
- Test: `test/scan_cod_screens_test.dart` (or a new `test/proof_dialog_test.dart`)

**Interfaces:**
- Consumes: `Order.collect` (Task 1), `ProofResult` fields (Task 2).

- [ ] **Step 1: Write failing widget tests**

```dart
testWidgets('shows "Collect 250.00 QAR" and requires amount+method when collect present', ...);
testWidgets('partial payment (collected < amount) is allowed to Save', ...);
testWidgets('split whose parts do not sum to collected blocks Save with a message', ...);
testWidgets('pos/fawran reveals a Payment reference field', ...);
testWidgets('fee>0 + fee not paid requires a feeUnpaidReason', ...);
```

- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** — replace the integer COD block: gate on `order.collect != null`; header `Text('Collect ${qar(order.collect!.amount)}')`; amount field is a decimal `TextField` whose value is sent as a **string** (validate with a `^\d+(\.\d{1,2})?$` regex, no float round-trip); method dropdown (cash/pos/fawran); optional "paid two ways" expands cash/pos/fawran split fields with a local balance check (`_splitBalances`); `paymentReference` field shown for pos/fawran; when `collect.fee != "0.00"` a "customer paid the fee?" switch + `feeUnpaidReason` dropdown; a refund section when `order.refund != null` (switch `refundPaid` + amount). Add an optional signature capture (reuse `image_picker`, store the path in `signaturePath`). A drawn-canvas signature pad is out of scope here — accepting a signature **image** satisfies spec 2.8. `_canSave` requires photo + (collect==null || (collectedAmount valid && method chosen && split balances && fee reason when needed)).
- [ ] **Step 4: Run** — `flutter test test/proof_dialog_test.dart` → PASS.
- [ ] **Step 5: Commit** — `feat(proof-ui): decimal COD, split, reference, unpaid-fee, refund in proof dialog`

---

### Task 4: Fail reason code + photo (write path + dialog)

**Files:**
- Modify: `lib/services/api_service.dart:41`, `lib/services/ezzy_api_service.dart:109-114`, `lib/services/mock_api_service.dart:90-97`, `lib/services/rest_api_service.dart`, `lib/services/offline_queue.dart:36`, `lib/state/orders_provider.dart:190-191`
- Modify: `lib/widgets/dialogs.dart:156-192` (`_FailureDialog` + `showFailureDialog` return type) and `lib/widgets/task_card.dart:143-145` (fail call site — keep it compiling)
- Test: `test/order_test.dart` or new `test/fail_flow_test.dart`, `test/ezzy_api_service_test.dart`

**Interfaces:**
- Produces:
```dart
Future<Order> addFailureReason(String orderId, String reason, {
  String? reasonCode, String? photoPath, double? lat, double? lng });
enum FailReason { customerNotHome, addressNotFound, customerRefused, customerUnreachable,
  vehicleIssue, wrongAddress, customerRequestedReschedule, codAmountDispute, other; String get wire; String get label; }
class FailResult { final String reason; final String? reasonCode, photoPath; const FailResult(...); }
```
- `showFailureDialog` now returns `Future<FailResult?>` (was `Future<String?>`); update the `task_card` call site to pass `reasonCode`/`photoPath` into `OrdersProvider.fail`.
- `OrdersProvider.fail` and `PendingAction` `'fail'` carry `reason`, `reasonCode`, `photoPath`, `lat`, `lng` (new params are optional, so other callers still compile).

- [ ] **Step 1: Write failing tests** — `addFailureReason` with `reasonCode:'customer_not_home'` sends `reason_code` + `notes`; a fail with a photo path sends it as the `photo` file; `FailReason.customerNotHome.wire == 'customer_not_home'`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** the `FailReason` enum, the signature change across implementors (EZZY posts `reason_code`, `notes`, optional `photo`/`latitude`/`longitude` to `complete/` with `status=failed`), the queue, and the provider. In `_FailureDialog` add a required reason-code dropdown, keep the free-text reason (still required, ≤1000 chars), add an optional photo picker.
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** — `feat(fail): reason code, optional photo, free-text reason`

---

### Task 5: GPS capture for proof & fail

**Files:**
- Modify: `lib/services/location_service.dart` (add one-shot fetch)
- Modify: `lib/widgets/task_card.dart:124-147` (pass lat/lng into deliver/fail)
- Test: `test/order_test.dart` or `test/location_oneshot_test.dart`

**Interfaces:**
- Consumes: `addProofOfDelivery`/`addFailureReason` `lat`/`lng` (Tasks 2, 4).
- Produces: `Future<GeoPoint?> LocationService.currentFix({Duration timeout})` — best-effort `Geolocator.getCurrentPosition`; returns `null` on denied/timeout (never throws).

- [ ] **Step 1: Write failing test** — `currentFix` returns `null` when the geolocator stub errors (no throw); `ProofResult`/`deliver` receive lat/lng when a fix is available (verify via the capturing mock from Task 2).
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** `currentFix`; in `task_card` deliver/fail handlers, `await context.read<DutyProvider>().locationFix()` (expose `currentFix` through `DutyProvider`) before `p.deliver(...)`/`p.fail(...)`, passing `lat`/`lng`. Non-blocking: a `null` fix just omits the fields.
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** — `feat(gps): attach best-effort location to proof and fail`

---

### Task 6: COD display migration (card, COD tab, scan)

**Files:**
- Modify: `lib/widgets/task_card.dart` (show `Collect …`, office `note`, refund), `lib/screens/cod_screen.dart:37-147`, `lib/screens/scan_screen.dart:184-195`
- Add: a lossless money-sum helper in `lib/widgets/fmt.dart`
- Test: `test/scan_cod_screens_test.dart`, `test/home_screen_test.dart`

**Interfaces:**
- Produces: `String sumMoney(Iterable<String> amounts)` in `fmt.dart` — sums in integer minor units (split on `.`), returns a 2-dp string; no binary-float accumulation.

- [ ] **Step 1: Write failing tests** — card shows `Collect 250.00 QAR` and the office note when present; `sumMoney(['200.50','120.00']) == '320.50'`; COD tab total uses `sumMoney` over `order.collect!.amount`; scan badge shows `qar(order.collect!.amount)`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** `sumMoney`; in `task_card` add a "Collect …" row (amber, like the dialog) when `order.collect != null`, a note row when `order.note != null`, and a refund row when `order.refund != null`; migrate `cod_screen` sums/labels and `scan_screen` badge to `collect`/`qar`/`sumMoney` instead of `codAmount` ints.
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** — `feat(ui): show Collect amount, office note, refund; decimal COD totals`

---

### Task 7: Surface backend 4xx messages + drop order on 403/409

**Files:**
- Modify: `lib/services/api_exception.dart:40-50`, `lib/state/orders_provider.dart:149-162`
- Test: `test/order_test.dart` or new `test/error_handling_test.dart`

**Interfaces:**
- `ApiException.userMessage`: for `forbidden` and `conflict`, return `message` when non-empty, else the current fallback text.
- `OrdersProvider._apply`: on a non-retryable `forbidden` or `conflict`, remove the order from `orders` locally, emit the server message, and `unawaited(fetch(silent:true))`.

- [ ] **Step 1: Write failing tests** — a forbidden `ApiException(forbidden,'This order was cancelled.')` has `userMessage == 'This order was cancelled.'`; after `deliver` fails with 403, the order is gone from `provider.orders` and the message was emitted on `provider.messages`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** both changes. Keep retryable kinds (network/timeout/server) queued as today.
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** — `feat(errors): show server 4xx message; drop order on 403/409 and refresh`

---

### Task 8: Login — "Email or username" + forgot password

**Files:**
- Modify: `lib/screens/login_screen.dart:54-80`
- Test: new `test/login_screen_test.dart`

- [ ] **Step 1: Write failing widget tests** — the field label reads `Email or username`; a username with no `@` passes validation and calls `AuthProvider.login`; a "Forgot password?" button is present and tapping it invokes `url_launcher` with `https://ezzydelivery.qa/password/reset/request/`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** — relabel the field, change the validator to accept any non-empty email **or** username, add a `TextButton('Forgot password?')` that launches the reset URL via `launchUrl`.
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** — `feat(login): email-or-username label + forgot-password link`

---

### Task 9: FCM registration + orders_changed refresh (ensure wiring)

**Files:**
- Read first: `lib/screens/home_shell.dart` (confirm whether `PushService.start` is already called)
- Modify: `home_shell.dart` and/or `lib/services/push_service.dart` only if wiring is missing
- Test: `test/home_shell_test.dart` (mock-based)

- [ ] **Step 1: Write failing test** — after sign-in, `MockApiService.registerDevice` (extend the mock to record the last token/platform) is called once; an injected "orders changed" callback triggers `OrdersProvider.fetch`.
- [ ] **Step 2: Run** → FAIL (or already passing — if so, record that and skip to commit).
- [ ] **Step 3: Implement** — ensure `PushService.start(() => ordersProvider.fetch(silent:true))` is called after login and `stop()` on logout. `PushService` already registers the token after login and on refresh (`push_service.dart:27-28`); only add wiring if absent.
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** — `feat(push): register device + refresh orders on push`

---

### Task 10: Wire details & reconciliation

**Files:**
- Modify (only where a test fails): `lib/services/ezzy_api_service.dart` (outgoing timestamps/offset), `lib/widgets/dialogs.dart:196-216` (postpone later-today message), `lib/models/task_mapper.dart` (city/zone, done in Task 1 — verify)
- Test: new `test/wire_details_test.dart`

- [ ] **Step 1: Write failing tests** — `LocationPing.toJson()['at']` ends in `Z`; `postpone` accepts a time later **today** (dialog returns non-null for `now + 2h`); `taskToOrder` maps `customer_city`→`city`, `customer_zone`→`zipCode`; order `id` is passed through verbatim (opaque, e.g. `SEM336-1003-AE155`).
- [ ] **Step 2: Run** → FAIL for any gap.
- [ ] **Step 3: Implement** only the failing bits. Document in code comments that trailing slashes and DRF Token auth are intentional for this backend (per Assumptions), and that `postponeOrder` remains unsupported server-side until the backend adds an endpoint (Open Question a).
- [ ] **Step 4: Run** — `flutter test` (whole suite) → PASS.
- [ ] **Step 5: Commit** — `chore(wire): offset timestamps, zone/city mapping, postpone-today; document slash/auth`

---

## Final verification

- [ ] `flutter analyze` → no new issues.
- [ ] `flutter test` → whole suite green.
- [ ] Whole-branch review (fresh reviewer) focusing on the Review Focus list, especially money correctness (no float round-trips) and offline replay.
