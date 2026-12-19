# Phase 1 — Backend Integration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the EZZY driver app talk to the real Django `ezzydelivery` backend over REST (Token auth, `DeliveryTask`→`Order` mapping), with COD collection at delivery and dev/prod base-URL flavors.

**Architecture:** Add a new `EzzyApiService implements ApiService` that targets `/api/v1/driver/...`, keeping the existing UI/state/offline-queue. A pure `taskToOrder` mapper + `mapTaskStatus` translate the backend's `DeliveryTask` JSON and status vocabulary into the app's `Order`/`OrderStatus`. `AppConfig` gains `ENV`-based flavor resolution. The `Order` model and deliver flow gain COD fields.

**Tech Stack:** Flutter 3.50.3 / Dart 3.14.3, `http`, `provider`, `flutter_secure_storage`, `flutter_test` + `http`'s `MockClient`.

**Spec:** `docs/superpowers/specs/2026-12-19-backend-integration-design.md`

## Global Constraints

- Base URL ends with `/`; endpoints are relative with trailing slashes (`driver/login/`, `driver/tasks/`, `driver/tasks/{id}/status/`, `driver/tasks/{id}/complete/`, `driver/location/`, `driver/device-token/`, `driver/logout/`).
- Auth header on every authed call: `Authorization: Token <accessToken>` (DRF TokenAuthentication — **never** `Bearer`).
- Login body uses `username` (not `email`): `{"username": <text>, "password": <text>}`.
- DRF tokens do not expire/refresh: `AuthSession.refreshToken = null`, `expiresAt = null`; a 401 triggers `onUnauthorized`.
- Backend driver status vocabulary: `for_review, pending, assigned, accepted, picked_up, start_ride, out_for_delivery, in_transit, contacted, non_reachable, address_pending, customer_confiration_pending, customer_delaying, dl_pending_payment, delivered, failed, rejected, cancelled`.
- COD: delivering an order with `codAmount > 0` must send `cod_collected=true`, `cod_amount_collected=<int>`, and `payment_method` ∈ {`cash`,`pos`,`fawran`}.
- Don't touch the backend. Keep `rest_api_service.dart` in the tree but unused.

## Review Focus

- **Wrong auth scheme** — if the header is `Bearer`, every authed call 401s. Task 4 test asserts the header is exactly `Token <key>`.
- **COD order delivered without cash confirmed** — backend returns 400 with a message; the driver must see it, not a generic failure. Task 4 test: delivering a COD order with `codCollected=false` surfaces `ApiException(validation, <backend message>)`.
- **Null/missing fields in task JSON** (`customer_address`, `cod_amount` null) — the mapper must produce an `Order` without throwing. Task 2 test feeds a minimal task.
- **List endpoint returns a bare JSON array**, not `{orders,...}` — `getOrders` must handle an array. Task 4 test returns `[...]`.
- **401 on an authed call** — must clear session and call `onUnauthorized` once. Task 4 test.

---

### Task 1: ENV-based flavor config

**Files:**
- Modify: `lib/config.dart`
- Test: `test/config_test.dart`

**Interfaces:**
- Produces: `String resolveBaseUrl(String env, String override)`; `AppConfig.apiBaseUrl` (getter), `AppConfig.useMock` (getter). Timeouts/intervals unchanged.

- [ ] **Step 1: Write failing test** `test/config_test.dart`:
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/config.dart';
void main() {
  test('override wins', () => expect(resolveBaseUrl('prod', 'http://x/api/v1/'), 'http://x/api/v1/'));
  test('dev default', () => expect(resolveBaseUrl('dev', ''), 'http://localhost:8000/api/v1/'));
  test('mock empty', () => expect(resolveBaseUrl('mock', ''), ''));
}
```
- [ ] **Step 2: Run, verify it fails** — `flutter test test/config_test.dart` → FAIL (resolveBaseUrl undefined).
- [ ] **Step 3: Implement** `resolveBaseUrl(String env, String override)` in `lib/config.dart`: if `override` non-empty return it; else map `dev`→`http://localhost:8000/api/v1/`, `prod`→`const String.fromEnvironment('PROD_BASE_URL', defaultValue: 'https://CHANGE-ME/api/v1/')`, `mock`/anything-else→`''`. Wire `AppConfig.apiBaseUrl => resolveBaseUrl(String.fromEnvironment('ENV', defaultValue: 'dev'), String.fromEnvironment('API_BASE_URL'))`; keep `useMock => apiBaseUrl.isEmpty` and existing timeouts.
- [ ] **Step 4: Run tests** → PASS.
- [ ] **Step 5: Commit** `feat(config): ENV-based dev/prod/mock base-URL flavors`.

---

### Task 2: Order COD fields + DeliveryTask→Order mapper

**Files:**
- Modify: `lib/models/order.dart` (add fields)
- Create: `lib/models/task_mapper.dart`
- Test: `test/task_mapper_test.dart`

**Interfaces:**
- Produces: `Order` gains `final int? codAmount; final String? paymentMethod;` (optional ctor params, round-tripped in `toJson`/`fromJson`/`copyWith`). `OrderStatus mapTaskStatus(String dl)`. `Order taskToOrder(Map<String,dynamic> j)` (accepts a list- or detail-serializer task map).

- [ ] **Step 1: Write failing test** `test/task_mapper_test.dart` covering:
  - `mapTaskStatus('out_for_delivery') == OrderStatus.inProgress`, `'delivered'→delivered`, `'rejected'→failed`, `'assigned'→pending`.
  - `taskToOrder({'id':7,'customer_name':'A','customer_phone':'+974','customer_address':'Doha','dl_task_status':'assigned','cod_amount':120})` yields `id=='7'`, `recipientName=='A'`, `address=='Doha'`, `status==pending`, `codAmount==120`.
  - `taskToOrder({'id':8,'dl_task_status':'picked_up'})` (minimal/nulls) does not throw; `codAmount==null`, `recipientName==''`.
- [ ] **Step 2: Run, verify fails.**
- [ ] **Step 3: Implement** the two fields on `Order` (default `null`, add to ctor/`fromJson`/`toJson`/`copyWith`), then `mapTaskStatus` (per Global Constraints: `picked_up/start_ride/out_for_delivery/in_transit/contacted/address_pending/customer_*/dl_pending_payment`→`inProgress`; `delivered`→`delivered`; `failed/rejected/cancelled/non_reachable`→`failed`; else→`pending`) and `taskToOrder` (id→String; names/address from `customer_*`; empty pickup; `location:null`; `deliveryWindow: TimeWindow(label: j['dl_task_date']?.toString())`; `items: const []`; `codAmount: (j['cod_amount'] as num?)?.toInt()`; `paymentMethod: j['payment_method'] as String?`; `updatedAt` from `updated_at`).
- [ ] **Step 4: Run tests** → PASS.
- [ ] **Step 5: Commit** `feat(models): COD fields + DeliveryTask→Order mapper`.

---

### Task 3: Extend deliver signature for COD (interface + mock + queue)

**Files:**
- Modify: `lib/services/api_service.dart`, `lib/services/mock_api_service.dart`, `lib/services/offline_queue.dart`
- Test: `test/mock_cod_test.dart`

**Interfaces:**
- Produces: `Future<Order> ApiService.addProofOfDelivery(String orderId, File photo, {String? receivedBy, String? otp, bool codCollected = false, int? codAmountCollected, String? paymentMethod})`. `PendingAction` deliver `data` gains keys `codCollected`,`codAmountCollected`,`paymentMethod`.

- [ ] **Step 1: Write failing test** `test/mock_cod_test.dart`: call `MockApiService().addProofOfDelivery('ORD-001', File('x.jpg'), codCollected:true, codAmountCollected:50, paymentMethod:'cash')` → returns `status==delivered`. (Compile-fails until signature updated.)
- [ ] **Step 2: Run, verify fails** (compile error on new named args).
- [ ] **Step 3: Implement** the new optional params on the interface and `MockApiService.addProofOfDelivery` (mock ignores COD, still returns delivered). In `offline_queue.dart` `PendingAction.run`, pass `codCollected: data['codCollected'] as bool? ?? false, codAmountCollected: data['codAmountCollected'] as int?, paymentMethod: data['paymentMethod'] as String?`.
- [ ] **Step 4: Run tests** → PASS.
- [ ] **Step 5: Commit** `feat(api): COD params on addProofOfDelivery (interface/mock/queue)`.

---

### Task 4: EzzyApiService adapter (the core)

**Files:**
- Create: `lib/services/ezzy_api_service.dart`
- Test: `test/ezzy_api_service_test.dart` (uses `package:http/testing.dart` `MockClient`)

**Interfaces:**
- Consumes: `taskToOrder`/`mapTaskStatus` (Task 2), `SessionStore`, `ApiException`/`ApiErrorKind`, `AppConfig`.
- Produces: `class EzzyApiService implements ApiService` with ctor `EzzyApiService({required String baseUrl, required SessionStore session, http.Client? client})`.

- [ ] **Step 1: Write failing tests** in `test/ezzy_api_service_test.dart`, each with a `MockClient` asserting method+path+headers+body and returning canned JSON:
  - `login('driver@x','pw')` POSTs `driver/login/` body `{"username":"driver@x","password":"pw"}`; given `{"token":"abc","driver":{"driver_id":5,"driver_phone":"+974","profile":{"first_name":"Alex","last_name":"Ray","email":"a@x","phone":"+974"}}}` → `session.accessToken=='abc'`, `user.id=='5'`, `user.name=='Alex Ray'`.
  - authed `getOrders()` sends header `Authorization: Token abc`; given a **bare array** `[{"id":7,"dl_task_status":"assigned","customer_name":"A","cod_amount":0}]` → `page.orders.single.id=='7'`, `page.nextCursor==null`.
  - header assertion: it is exactly `Token abc`, never containing `Bearer`.
  - `addProofOfDelivery('7', photo, codCollected:true, codAmountCollected:50, paymentMethod:'cash')` POSTs multipart `driver/tasks/7/complete/` with fields `status=delivered, cod_collected=true, cod_amount_collected=50, payment_method=cash` and file `photo`.
  - COD rejection: complete returns 400 `{"error":"...confirm COD..."}` → throws `ApiException(validation, contains 'COD')`.
  - `addFailureReason('7','no answer')` POSTs `driver/tasks/7/complete/` `{"status":"failed","notes":"no answer"}`.
  - `updateOrderStatus('7', OrderStatus.inProgress)` POSTs `driver/tasks/7/status/` `{"status":"out_for_delivery"}`.
  - `sendLocation(LocationPing(25.1,51.2,8,DateTime.now()))` POSTs `driver/location/` `{"latitude":25.1,"longitude":51.2,"accuracy":8.0}`.
  - `registerDevice('tok','android')` POSTs `driver/device-token/` `{"token":"tok","platform":"android"}`.
  - a 401 on `getOrders` clears the session and calls `onUnauthorized` once.
  - `postponeOrder('7', DateTime.now())` throws `ApiException(validation, "Postpone isn't supported by the server yet")`.
- [ ] **Step 2: Run, verify fails** (class undefined).
- [ ] **Step 3: Implement** `EzzyApiService`. Shared `_send`/`_sendMultipart` helpers set `Accept: application/json` and, when authed, `Authorization: Token <accessToken>` from `SessionStore`. Decode: 2xx→parsed JSON (may be `List` or `Map`); else build `ApiException` by status (400/422→validation, 401→unauthorized, 403→forbidden, 404→notFound, 409→conflict, ≥500→server) with message from body `message`||`error`||`detail`||`'HTTP <code>'`. On 401 for an authed call: `session.clear()` then `onUnauthorized?.call()`. Map methods per spec §4; `login` saves `AuthSession(user, accessToken: token, refreshToken: null, expiresAt: null)`; `getOrders` wraps the array via `taskToOrder` into `OrdersPage(list, nextCursor: null)`; `logout` POSTs `driver/logout/` then always `session.clear()`, never throws; `reportError` is a no-op; `dailyReport` returns a short fixed "Daily report isn't available from this server yet." string; `postponeOrder` throws the validation exception above.
- [ ] **Step 4: Run tests** → PASS.
- [ ] **Step 5: Commit** `feat(api): EzzyApiService adapter for /api/v1/driver`.

---

### Task 5: Wire-up — main, deliver COD UI, provider, manifest

**Files:**
- Modify: `lib/main.dart`, `lib/widgets/dialogs.dart`, `lib/widgets/task_card.dart`, `lib/state/orders_provider.dart`, `lib/screens/login_screen.dart`, `android/app/src/main/AndroidManifest.xml`

**Interfaces:**
- Consumes: `EzzyApiService` (Task 4), extended deliver signature (Task 3), `Order.codAmount` (Task 2).

- [ ] **Step 1 (test):** `test/proof_result_test.dart` — `ProofResult('p.jpg', codCollected:true, codAmountCollected:50, paymentMethod:'cash')` exposes those values. Run → fails.
- [ ] **Step 2: Implement UI/wiring:**
  - `main.dart`: replace `RestApiService(...)` with `EzzyApiService(baseUrl: AppConfig.apiBaseUrl, session: session)`.
  - `dialogs.dart`: extend `ProofResult` with `codCollected`/`codAmountCollected`/`paymentMethod`; in `_ProofDialog`, when `widget.order.codAmount != null && widget.order.codAmount! > 0`, show a COD section (amount prefilled from `codAmount`, a "Cash collected" switch, a payment-method selector `cash`/`pos`/`fawran`) and require it before enabling Save; return those in `ProofResult`.
  - `task_card.dart:127`: pass `codCollected: r.codCollected, codAmountCollected: r.codAmountCollected, paymentMethod: r.paymentMethod` into `p.deliver(...)`.
  - `orders_provider.dart`: extend `deliver(...)` with the same optional params and put them into the queued `data` map.
  - `login_screen.dart:57`: relabel field to `'Username or Email'` (value still passed as-is; backend treats it as username).
  - `AndroidManifest.xml`: add `INTERNET`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `POST_NOTIFICATIONS` uses-permission and a `<queries>` block for `tel`/`https` intents (per `scripts/setup_platforms.sh`).
- [ ] **Step 3: Run `flutter analyze` and `flutter test`** → no errors; all tests PASS.
- [ ] **Step 4: Commit** `feat(app): wire EzzyApiService + COD deliver UI + Android permissions`.

---

### Task 6: Live smoke test against local backend

**Files:** none (verification only).

- [ ] **Step 1:** Start Django: in `venvezdl`, `python manage.py runserver 0.0.0.0:8000`; ensure an **approved** driver user + an assigned, published `DeliveryTask` exist.
- [ ] **Step 2:** `adb reverse tcp:8000 tcp:8000` with the phone connected (USB debugging on).
- [ ] **Step 3:** `flutter run --dart-define=ENV=dev -d <android-device-id>`.
- [ ] **Step 4:** Verify: login, task list loads, open task, Start, Deliver (photo; COD step for COD orders), Fail with reason; confirm `DriverLocation` rows appear while on duty; expire/delete the token server-side → app returns to login.
- [ ] **Step 5:** Record results in the spec's §9; file any gaps as follow-ups. Commit any fixes made.
