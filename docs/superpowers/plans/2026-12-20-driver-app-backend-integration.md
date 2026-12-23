# Driver App ↔ Backend Integration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the EZZY Flutter driver app record money at the door (COD amount, payment method, split, reference, unpaid-fee reason, refunds), capture failure reason codes / photos / GPS, surface the backend's own 4xx messages, and fix login + wire details — all additively, against the existing `EzzyApiService` (`DeliveryTask`, DRF Token, trailing-slash paths).

**Architecture:** Additive change on the running app. New money is modelled as **decimal strings** (`Collect`/`Refund` value objects on `Order`), never floats. All new wire fields are mapped in one place — `lib/services/ezzy_api_service.dart` + `lib/models/task_mapper.dart` — so a wrong backend field name is a one-file fix. The `ApiService` interface gains optional parameters, so `MockApiService`, `RestApiService`, and the offline queue all move together. No Phase 2/3 feature is removed.

**Tech Stack:** Flutter/Dart, `provider`, `http` (multipart), `image_picker`, `geolocator`, `url_launcher`, `shared_preferences`; tests with `flutter_test`.

**Spec:** [../../BACKEND_CHANGES.md](../../BACKEND_CHANGES.md) (full detail: every field, rule and server message, sections 1–5) and [../../FLUTTER_CHANGES.md](../../FLUTTER_CHANGES.md) (overview + the coding-agent prompt / build order). Base contract: [../../BACKEND_TODO.md](../../BACKEND_TODO.md).

**Build order (from the FLUTTER_CHANGES prompt):** ship **money (Tasks 1–3, 6) + errors/sessions (Task 7)** together — the app cannot close a COD job without them — then push (Task 9), then the smaller additions (Tasks 4, 5, 8), then the proof-photo cache (Task 11). Tasks 1–11 below are ordered by dependency, not ship priority.

## Global Constraints

- Currency is **QAR**. Money amounts are **2-decimal-place strings** (e.g. `"250.00"`). Never parse an authoritative amount into a `double`/`int` for display or for sending back. Display via `qar()` / `amount2()` in `lib/widgets/fmt.dart`.
- `paymentMethod` ∈ `{cash, pos, fawran}`. Required only when `collectedAmount` > 0 (a `"0.00"`/refund-only submit may omit it, but if present it must be one of the three). If the customer paid **nothing** on a COD order, the driver is sent to **Fail**, not delivered with 0.
- `feeUnpaidReason` ∈ `{seller_pays, customer_refused}`.
- `reasonCode` ∈ `{customer_not_home, address_not_found, customer_refused, customer_unreachable, vehicle_issue, wrong_address, customer_requested_reschedule, cod_amount_dispute, other}`.
- `paymentSplit` keys are payment methods; its values must sum to `collectedAmount`.
- `collectedAmount` may be **less** than `collect.amount` (partial payment); the server caps it at 110% of COD and returns 422 otherwise — the app shows that message, it does not re-implement the cap.
- Forgot-password URL (verbatim): `https://ezzydelivery.qa/password/reset/request/`.
- Every outgoing timestamp carries `Z` or an offset (use `DateTime.toUtc().toIso8601String()`).
- **Additive only.** Keep every Phase 2/3 feature and every existing `ApiService` method. Spec Section 4 is stale for this repo — do not act on it.
- **Show the server `message` verbatim** on every 403 / 409 / 422 / 429. These texts (BACKEND_CHANGES §1d, §5) are written for drivers — never replace them with a generic string.
- **Order-drop rule:** on **403**, or **409 whose message is "This order was cancelled."**, remove the order from the local list and reload. On **any other 409**, keep the order, show the message, and reload that order so the driver can retry.
- **Idempotent deliver:** a `/proof` retry of an order that already went through returns **200** with the delivered order — treat it as success, never a duplicate.
- **`otp` delivery code:** the proof dialog always offers an optional code field. On the 422 code messages, keep the driver on the screen focused on that field. If the code was right but the delivery was refused for another reason, resend the **same** code next try.
- **`proofUrl` is per-response and signed** — cache proof photos by order `id` + `updatedAt`, never by URL; on a 404 "expired" reload the order (Task 11).
- **Sessions:** never re-login on app start — keep the session and refresh it (login is rate-limited, 429). On 401 "session expired" refresh once then sign-in; on 401 "account can no longer use the app" go to sign-in without retry; a second-phone sign-in signs this phone out — land on sign-in with no loop.
- Wire transport is isolated to `EzzyApiService` + `task_mapper.dart`. The spec's clean contract (no trailing slash, these exact paths/field names) is authoritative; the running code currently uses trailing-slash `DeliveryTask` endpoints + DRF Token. Keep behavior transport-agnostic; switching paths/field names is a one-file change (see Assumptions).

## Review Focus

- **409 message-dependent drop**: "This order was cancelled." (and 403) must drop the order and reload; **every other 409** (e.g. "The office changed this order. Refresh and try again.") must keep it in the list. Getting this backwards loses live orders. — Task 7.
- **Idempotent deliver retry**: a queued/retried `/proof` for an already-delivered order returns 200 and must surface as success, not an error or duplicate. — Tasks 2, 7.
- **Partial / zero COD**: `collectedAmount` < `collect.amount` is allowed and sent; `collectedAmount` 0 on a COD order routes the driver to Fail rather than delivering. — Task 3.
- **Split that doesn't balance** (`paymentSplit` values ≠ `collectedAmount`): the dialog blocks Save locally with a message, before any request. — Task 3.
- **Offline COD deliver**: a queued `deliver` action serializes and replays every payment/refund/signature/gps field unchanged after a cold start. — Task 2.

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
testWidgets('shows "Collect 250.00 QAR" and requires amount when collect present', ...);
testWidgets('method required only once collectedAmount > 0', ...);
testWidgets('collectedAmount 0 disables Save and points the driver to Fail', ...);
testWidgets('partial payment (collected < amount) is allowed to Save', ...);
testWidgets('split whose parts do not sum to collected blocks Save with a message', ...);
testWidgets('pos/fawran reveals a Payment reference field', ...);
testWidgets('fee>0 + fee not paid requires a feeUnpaidReason', ...);
testWidgets('a Delivery code (otp) field is always present', ...);
```

- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** — replace the integer COD block: gate on `order.collect != null`; header `Text('Collect ${qar(order.collect!.amount)}')`; amount field is a decimal `TextField` whose value is sent as a **string** (validate with a `^\d+(\.\d{1,2})?$` regex, no float round-trip); method dropdown (cash/pos/fawran); optional "paid two ways" expands cash/pos/fawran split fields with a local balance check (`_splitBalances`); `paymentReference` field shown for pos/fawran; when `collect.fee != "0.00"` a "customer paid the fee?" switch + `feeUnpaidReason` dropdown; a refund section when `order.refund != null` (switch `refundPaid` + amount). Add an optional signature capture (reuse `image_picker`, store the path in `signaturePath`). A drawn-canvas signature pad is out of scope here — accepting a signature **image** satisfies spec 2.8. Keep the `otp` field always visible (optional). `_canSave` requires photo + (collect==null || (collectedAmount valid && collectedAmount>0 && method chosen when >0 && split balances && fee reason when needed)). When `collectedAmount` is 0 on a COD order, disable Save and show "If the customer paid nothing, report a failed delivery." The 422-stays-on-screen behavior lives in Task 7 (the dialog itself just produces a valid `ProofResult`).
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

### Task 7: Server messages, 4xx/429 handling, and order-drop rules

**Files:**
- Modify: `lib/services/api_exception.dart:1-54` (add `rateLimited`; verbatim messages), `lib/services/ezzy_api_service.dart:435-445` (map 429 → `rateLimited`), `lib/services/rest_api_service.dart` (same mapping), `lib/state/orders_provider.dart:149-162`
- Test: new `test/error_handling_test.dart`

**Interfaces:**
- `ApiErrorKind` gains `rateLimited` (HTTP 429). `_decode` maps `429 => rateLimited`.
- `ApiException.userMessage`: for `forbidden`, `conflict`, `validation`, `notFound`, `rateLimited`, return the server `message` when non-empty, else the current fallback. (network/timeout/server keep the friendly retry copy.)
- `ApiException.isRetryable` stays false for `rateLimited` (do not auto-retry 429 in the queue).
- `OrdersProvider._apply`, on a non-retryable failure:
  - `forbidden` **or** (`conflict` **and** `message` contains "cancelled"): remove the order from `orders`, emit the message, `unawaited(fetch(silent:true))`.
  - any other `conflict`/`notFound`/`validation`/`rateLimited`: keep the order, roll back the optimistic change, emit the message; on a plain `conflict` also `unawaited(fetch(silent:true))`.

- [ ] **Step 1: Write failing tests**
```dart
test('429 maps to rateLimited and is not retryable', () { ... expect(e.kind, ApiErrorKind.rateLimited); expect(e.isRetryable, false); });
test('userMessage returns the server message for 403/409/422/429', ...);
test('deliver 403 removes the order and emits the server message', ...);
test('deliver 409 "cancelled" removes the order; 409 "office changed" keeps it', ...);
test('deliver 200 on an already-delivered retry is treated as success (no rollback)', ...);
```
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** the enum + mappings + `_apply` branch. The 401 session flows (refresh-once then sign-in; "account can no longer use the app" → sign-in no-retry) already run through `onUnauthorized`/`AuthProvider.handleExpiredSession` — verify they surface the server message and don't loop; adjust only if they do. Retryable kinds (network/timeout/server) stay queued as today.
- [ ] **Step 4: Run** — `flutter test test/error_handling_test.dart` → PASS.
- [ ] **Step 5: Commit** — `feat(errors): verbatim 4xx/429 messages; message-aware 403/409 order drop`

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

- [ ] **Step 1: Write failing tests** — `LocationPing.toJson()['at']` ends in `Z`; `postpone` accepts a time later **today** (dialog returns non-null for `now + 2h`); `taskToOrder` maps `customer_city`→`city`, `customer_zone`→`zipCode`; order `id` is passed through verbatim (opaque, e.g. `SEM336-1003-AE155`); `getOrders` omits blank `cursor`/`from`/`to`/`limit` from the query (blank = not sent); `LocationService` sends at most one ping/minute (already `AppConfig.locationInterval = 60s`; assert it) and treats a `rateLimited` from `/driver/location` as a silent back-off.
- [ ] **Step 2: Run** → FAIL for any gap.
- [ ] **Step 3: Implement** only the failing bits. Document in code comments that the trailing-slash/DRF-Token transport is the current backend (per Assumptions) and that `postponeOrder` remains unsupported server-side until the backend adds an endpoint (Open Question a). Keep the saved-session restore (no re-login on app start) as-is.
- [ ] **Step 4: Run** — `flutter test` (whole suite) → PASS.
- [ ] **Step 5: Commit** — `chore(wire): offset timestamps, zone/city mapping, postpone-today; document slash/auth`

---

### Task 11: Proof-photo cache by order id (signed `proofUrl`)

**Files:**
- Modify: `lib/widgets/task_card.dart:97-104,168-170` (`_proofImage`)
- Test: new `test/proof_photo_test.dart`

**Interfaces:**
- Consumes: `Order.id`, `Order.updatedAt`, `Order.proofOfDelivery` (the per-response signed URL).

**Why:** `proofUrl` changes on every response and expires after 7 days (BACKEND_CHANGES §1e). Keying an image cache on the URL defeats caching and reloads the photo every list refresh.

- [ ] **Step 1: Write failing test** — the proof `Image.network` is built with a stable `key`/`cacheKey` derived from `order.id` + `order.updatedAt` (not the URL); on an image load error the card calls `OrdersProvider.fetch(silent:true)` once to refresh the (expired) link.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** — give the network image a `ValueKey('${order.id}:${order.updatedAt}')` and an `errorBuilder` that triggers a one-shot refresh. (Optional: add `cached_network_image` with `cacheKey: order.id` if the team wants real disk caching — note it, don't add the dependency unless asked.)
- [ ] **Step 4: Run** — `flutter test test/proof_photo_test.dart` → PASS.
- [ ] **Step 5: Commit** — `feat(proof): cache proof photo by order id, refresh on expired link`

---

## Final verification

- [ ] `flutter analyze` → no new issues.
- [ ] `flutter test` → whole suite green.
- [ ] Whole-branch review (fresh reviewer) focusing on the Review Focus list, especially money correctness (no float round-trips) and offline replay.
