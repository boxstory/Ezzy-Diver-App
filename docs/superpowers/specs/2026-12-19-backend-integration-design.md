# EZZY Driver App ↔ EzzyDelivery backend integration — design

Date: 2026-12-19
Status: Draft for review (Stage B of the setup) — **Phase 1 of a multi-phase build**
Scope: Make the Flutter driver app (`complete-app` branch) talk to the existing
Django `ezzydelivery` backend over REST only, **adapting the app to the backend
(the production backend is not modified)**, and build the app out to cover the
backend's full driver feature set over several phases. This document specifies
**Phase 1: core delivery + COD**. Phases 2–7 are listed in §11 and get their own
specs.

### Phase plan (confirmed with user)
Build **Phase 1 first, then review** on a real phone before continuing. The user
wants **all** backend driver features; priority areas flagged: COD & payments,
notifications & push, hub pickup batches, earnings & settlements.
1. **Phase 1 — core delivery + COD** (this doc): auth, task list/detail, accept/
   reject, start, **deliver with COD**, fail, report-issue, on-duty + location.
2. Earnings (transactions)  3. Settlements  4. COD reconciliation (pending/submit/
   bulk)  5. Notifications + FCM push  6. Hub pickup batches  7. Documents,
   dashboard, statistics, performance-metrics, app-config, lookups.

## 1. Intent

- The app already exists and is cleanly layered: `ApiService` is an interface,
  `RestApiService` is one implementation written to the *idealised* contract in
  `docs/API.md`. That contract does **not** match the real backend.
- The real backend (`ezzydelivery/ezzy_api`) exposes a full driver API under
  `/ezzy_api/.../driver/...` using DRF **TokenAuthentication** and a rich
  `DeliveryTask` domain.
- Goal: a new `ApiService` implementation that speaks the real backend dialect,
  plus a `DeliveryTask → Order` mapper, plus dev/prod base-URL flavors. The UI,
  state (`OrdersProvider`, `AuthProvider`, `DutyProvider`), offline queue and
  models stay as-is wherever possible.

Success = driver can log in against a local `runserver`, see their assigned
tasks, start a delivery, mark delivered with a photo, mark failed with a reason,
and have location pings accepted — all over REST, with no DB access from the app.

## 2. The mismatch (why this work exists)

| Concern | App expects (`docs/API.md`) | Backend actually provides |
|---|---|---|
| Auth | JWT-style `{accessToken, refreshToken, expiresAt}`, `Bearer` header, refresh flow | DRF **Token** (`{token, driver}`), header `Authorization: Token <key>`, **no refresh/expiry** |
| Login creds | `{email, password}` | `{username, password}` |
| List | `GET /driver/orders` → `{orders, nextCursor}` of `Order` | `GET /driver/tasks/` → **array** of `DeliveryTask` (list serializer) |
| Start | `POST /orders/{id}/status {status:"in_progress"}` | `POST /driver/tasks/{id}/status/ {status:"out_for_delivery"}` (state-machine-checked) |
| Deliver | `POST /orders/{id}/proof` multipart `photo` | `POST /driver/tasks/{id}/complete/ {status:"delivered", photo, cod_collected, cod_amount_collected, ...}` |
| Fail | `POST /orders/{id}/fail {reason}` | `POST /driver/tasks/{id}/complete/ {status:"failed", notes}` |
| Postpone | `POST /orders/{id}/postpone {scheduledAt}` | **no equivalent** for drivers |
| Daily report | `GET /driver/reports/daily` | **no equivalent** (has `driver/statistics`, `driver/performance-metrics`) |
| Location | `POST /driver/location {lat,lng,accuracy,at}` | `POST /driver/location/ {latitude,longitude,accuracy?,speed?}` |
| Device token | `POST /driver/devices {token,platform}` | `POST /driver/device-token/ {token,platform}` |
| Error report | `POST /app/errors` | **no equivalent** |

## 3. Decisions

1. **Adapt the app, not the backend.** New file `lib/services/ezzy_api_service.dart`
   implementing `ApiService` against the real endpoints. `rest_api_service.dart`
   is kept for reference but no longer wired in. `main.dart` constructs
   `EzzyApiService` instead of `RestApiService`.
2. **Token auth.** `EzzyApiService` sends `Authorization: Token <key>`. `AuthSession`
   stores the DRF token as `accessToken`, `refreshToken = null`, `expiresAt = null`.
   Because DRF tokens don't expire, the auto-refresh path becomes a no-op; a 401
   simply triggers `onUnauthorized` → forced re-login (unchanged UX).
3. **Base URL path prefix = `/api/v1/`** (confirmed from `ezzydelivery/urls.py`:
   `path('api/v1/', include('ezzy_api.urls'))`, with legacy `path('api/', …)`).
   So the full base is `http://<host>:8000/api/v1/` and the service keeps relative
   paths (`driver/login/`, `driver/tasks/`, …). Trailing slashes are kept
   (Django `APPEND_SLASH`).
4. **Dev/prod flavors** via `--dart-define`:
   - `ENV=dev` (default) → dev base URL; `ENV=prod` → prod base URL.
   - Android emulator-vs-device host handled by the dev URL value the user runs with.
   - Mock mode still available when `ENV=mock` or no URL resolves.
5. **COD, postpone, daily report, error-report** gaps handled explicitly (§6).

## 4. Endpoint & field mapping (the adapter contract)

Base = `<flavorBaseUrl>` (ends with `/`). Header on all authed calls:
`Authorization: Token <accessToken>`, `Accept: application/json`.

### login(email, password) → AuthSession
- `POST driver/login/` body `{"username": email.trim(), "password": password}`
- 200 `{token, driver}` →
  - `accessToken = token`, `refreshToken = null`, `expiresAt = null`
  - `user.id = driver.driver_id` (as String)
  - `user.name = "{profile.first_name} {profile.last_name}".trim()` or `driver.driver_code`
  - `user.email = driver.profile.email`
  - `user.phone = driver.driver_phone ?? driver.profile.phone`
  - `user.role = "driver"`
- 401 `{error}` → `ApiException(unauthorized)`; 403 not-a-driver/not-approved → `forbidden`.
  (Adapter maps `{error}` body to `message` since the app reads `{"message": …}`.)

### logout()
- `POST driver/logout/` (empty body ok). Always `_session.clear()` locally. Never throws.

### getOrders(...) → OrdersPage
- `GET driver/tasks/` (app's from/to/cursor/limit ignored by backend; harmless).
- 200 is a JSON **array**. Map each item (DeliveryTaskListSerializer) → `Order`:
  - `id = item.id` (String)
  - `recipientName = item.customer_name`, `recipientPhone = item.customer_phone`
  - `address = item.customer_address`, `city = ""`, `zip = ""`
  - `status = mapStatus(item.dl_task_status)` (§5)
  - `items = []` (list serializer has none — see §6.4)
  - `deliveryWindow = TimeWindow(label: item.dl_task_date)`
  - pickup fields = empty; `location = null`
  - `updatedAt = item.updated_at`
- `OrdersPage(orders, nextCursor: null)` (backend endpoint is unpaged).

### updateOrderStatus(id, OrderStatus.inProgress) → Order
- `POST driver/tasks/{id}/status/` body `{"status": "out_for_delivery"}`
- On 200 map returned task → Order (or GET detail then map). The backend enforces
  a state machine; if it returns 400/409 the app surfaces the message unchanged.
- Only `inProgress` is sent here (deliver/fail/postpone use their own methods).

### addProofOfDelivery(id, photo, {receivedBy, otp, codCollected, codAmountCollected, paymentMethod, paymentSplit}) → Order
The `ApiService.addProofOfDelivery` signature gains optional COD/payment args
(Phase 1 scope — see §6.1).
- `POST driver/tasks/{id}/complete/` multipart:
  - `status = "delivered"`, file field `photo`
  - `notes = receivedBy` (if present); `otp` appended to notes if present
  - **COD (for orders with `codAmount > 0`):** `cod_collected = true`,
    `cod_amount_collected = <amount>`, and `payment_method` (`cash`/`pos`/`fawran`)
    or split fields `payment_split_cash|pos|fawran`.
  - `completion_latitude/longitude` from the current GPS fix if available.
- On 200 map task → Order (delivered, `proofUrl` from response if present).
- The deliver UI gains a COD confirmation step when the order carries COD
  (amount prefilled, collected toggle, payment method). Non-COD orders are
  unchanged (photo + optional received-by).

### addFailureReason(id, reason) → Order
- `POST driver/tasks/{id}/complete/` body `{"status":"failed","notes": reason}`

### postponeOrder(id, when) → Order  — **gap, see §6.2**

### dailyReport(day) → String  — **gap, see §6.3**

### sendLocation(LocationPing p)
- `POST driver/location/` body `{"latitude": p.lat, "longitude": p.lng, "accuracy": p.accuracyMeters}`

### registerDevice(token, platform)
- `POST driver/device-token/` body `{"token": token, "platform": platform}`

### reportError(message, stack)  — **gap, see §6.5** (no-op, never throws)

## 5. Status mapping (`dl_task_status` ↔ `OrderStatus`)

Backend → app (for display/list):
- `for_review, pending, assigned, accepted` → `pending`
- `picked_up, start_ride, out_for_delivery, in_transit, contacted` → `inProgress`
- `delivered` → `delivered`
- `failed, rejected, cancelled, non_reachable` → `failed`
- `address_pending, customer_confiration_pending, customer_delaying, dl_pending_payment`
  → `inProgress` (still actionable) — confirm desired bucket at review.

App action → backend status:
- `start` (inProgress) → `out_for_delivery` (via `/status/`)
- `deliver` → `delivered` (via `/complete/`)
- `fail` → `failed` (via `/complete/`)

Note: the backend state machine (`task_can_transition`) may require the task to
be `accepted`/`picked_up` before `out_for_delivery`. If live testing shows the
"Start" transition is rejected, the adapter's `updateOrderStatus` will first
ensure acceptance (`POST /driver/tasks/{id}/accept/`) then set the in-progress
status. This will be confirmed against a real task during Stage B testing.

## 6. Known gaps & how v1 handles them

1. **COD collection — IN SCOPE for Phase 1.** Backend blocks delivering a COD
   order unless the driver confirms cash collected. Phase 1 adds: `codAmount`
   (+ optional `paymentMethod`) to the `Order` model (sourced from the task's
   `cod_amount`), a COD confirmation step in the deliver flow (amount prefilled,
   collected toggle, payment method cash/pos/fawran, optional split), and the
   extra fields on `addProofOfDelivery` → `/complete/`. Non-COD orders keep the
   simple photo flow.
2. **Postpone.** No driver endpoint. **v1:** `postponeOrder` throws a friendly
   `ApiException(validation, "Postpone isn't supported by the server yet")`; the
   Postpone button stays but reports the limitation. (Alternative: hide the button.)
3. **Daily report.** **v1:** `dailyReport` returns a short message from
   `driver/statistics` if trivially shaped, else a "not available" string. No
   backend change.
4. **List is lean** (no items, no geo, no time window). Maps/items degrade
   gracefully (maps open by address string; item count shows 0). Optional
   follow-up: fetch `GET /driver/tasks/{id}/` detail to enrich a tapped order.
5. **Error reporting.** No endpoint → `reportError` is a no-op (logs locally).

## 7. Flavors (`lib/config.dart`)

Replace the single `API_BASE_URL` with an environment selector:
- `const env = String.fromEnvironment('ENV', defaultValue: 'dev')`
- Map: `dev → http://<laptop-LAN-IP>:8000/api/v1/` for a USB device (or
  `http://10.0.2.2:8000/api/v1/` for an emulator); `prod → https://<prod-domain>/api/v1/`;
  `mock → ''` (mock service).
- Allow `--dart-define=API_BASE_URL=` to override any flavor (keeps current behavior).
- `useMock = resolvedBaseUrl.isEmpty`.
- The exact `<prefix>` and dev host are filled in at implementation after
  confirming `ezzydelivery/urls.py` and asking which the user runs (USB device
  needs the laptop's LAN IP, not `10.0.2.2`).

## 8. Files touched

- **New:** `lib/services/ezzy_api_service.dart` (adapter), `lib/models/task_mapper.dart`
  (DeliveryTask JSON → Order) — or fold the mapper into the service.
- **Edit:** `lib/config.dart` (flavors), `lib/main.dart` (construct `EzzyApiService`),
  `lib/models/order.dart` (add `codAmount`, optional `paymentMethod`),
  `lib/services/api_service.dart` (extend `addProofOfDelivery` signature for COD),
  `lib/services/mock_api_service.dart` + `lib/services/offline_queue.dart`
  (carry the new deliver args), the deliver dialog in `lib/widgets/dialogs.dart`
  / `lib/screens/dashboard_screen.dart` (COD confirmation step),
  and `android/app/src/main/AndroidManifest.xml` (INTERNET, location, camera,
  POST_NOTIFICATIONS, DIAL/VIEW queries — per `scripts/setup_platforms.sh`).
- **Maybe edit:** `lib/screens/login_screen.dart` (label "Username" instead of
  "Email") — cosmetic, confirm at review.
- **Unchanged:** state providers (beyond passing new deliver args), session_store, theme.
- **Tests:** unit tests for status mapping, task→Order mapping (incl. COD), login
  shape, and the COD complete body, using an `http` mock client (mirrors `test/`).

## 9. Testing

1. `flutter analyze` + `flutter test` (mapping/unit tests).
2. Against local `runserver` on the laptop, from a USB phone pointed at the
   laptop's LAN IP: login with a known approved driver, pull tasks, start, deliver
   (non-COD), fail. Verify `DriverLocation` rows are created from on-duty pings.
3. Confirm 401 handling (expire/delete token → app returns to login).

## 10. Open questions for review

- Prod domain: what is the public base URL of the live backend? (Prefix is
  confirmed as `/api/v1/`; I only need the prod host for the `prod` flavor.)
- Postpone: show-with-message — **decided: keep button, show "not supported"**.
- COD: **decided: in Phase 1**.

## 11. Roadmap (later phases, each its own spec)

Phase 1 (this doc) lands the foundation every later phase reuses: Token auth +
session, the `EzzyApiService` adapter, the `DeliveryTask → Order` mapper, flavors,
and the delivery flow with COD. Subsequent phases (priority per user: COD &
payments, notifications & push, hub batches, earnings & settlements):

2. **Earnings** — `driver/transactions`, `driver/transactions/{code}`. New
   `Transaction` model + earnings screen.
3. **Settlements** — `driver/settlements`, `driver/settlements/{code}`. New
   `Settlement` model + statements screen.
4. **COD reconciliation** — `driver/cod/pending`, `cod/submit`, `cod/submit-bulk`.
   Screen to hand collected cash to the office.
5. **Notifications + push** — `driver/notifications`, `notifications/mark-read`,
   `device-token`; Firebase project + `google-services.json`; FCM wire-up
   (push_service already stubbed).
6. **Hub pickup batches** — `driver/hub-batches[...]` list/detail/accept/status.
7. **Documents, dashboard & stats** — task/driver document upload,
   `driver/dashboard`, `statistics`, `performance-metrics`, `app-config`,
   `order/lookup`, `pickup-locations`.

Known cross-cutting follow-ups: enrich tapped-order detail via
`GET driver/tasks/{id}/` (items, geo, time windows); map driver availability to
`driver/set-status` from the on-duty switch.
