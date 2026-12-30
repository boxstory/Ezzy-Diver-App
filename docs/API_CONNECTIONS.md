# API Connections — Flutter driver app ↔ Django backend

Complete map of every endpoint the Flutter driver app calls and how the app
is wired to reach it. Companion to [API.md](API.md) (the frozen request/response
contract) and [BACKEND_TODO.md](BACKEND_TODO.md) (backend build status).

_Last verified: 2026-12-23, against `lib/services/*` and `ezzydelivery/{driver_api,ezzy_api}/urls.py`._

---

## 1. The big picture

The app talks to the backend through a single Dart interface, `ApiService`
(`lib/services/api_service.dart`). At runtime one implementation is chosen in
`lib/main.dart`:

```
                    ┌─────────────────────────┐
  UI / providers ──▶│  ApiService (interface) │
                    └───────────┬─────────────┘
                 ┌──────────────┴───────────────┐
                 ▼                               ▼
         MockApiService                   HybridApiService         ← production
      (in-memory, for tests/              (composes the two
       demo; no network)                   real backends)
                                     ┌───────────┴────────────┐
                                     ▼                        ▼
                             RestApiService            EzzyApiService
                            "orders API"               "wallet/profile API"
                            → Django app: driver_api   → Django app: ezzy_api
                            Bearer token, NO trailing / DRF token, trailing /
```

- **Base URL** (`lib/config.dart`): `https://ezzydelivery.qa/api/v1/` in release;
  `http://localhost:8000/api/v1/` (or `http://10.0.2.2:8000/api/v1/` on the Android
  emulator) in debug. Override with `--dart-define=API_BASE_URL=…`.
- **Both backend apps are mounted at the same `/api/v1/` prefix** (project
  `ezzydelivery/urls.py`): `driver_api` first, then `ezzy_api`. They don't collide
  because their path shapes differ — `driver_api` uses no trailing slash
  (`driver/orders`, `orders/<id>/status`), `ezzy_api` uses a trailing slash and
  different names (`driver/tasks/`, `driver/dashboard/`).
- **Two sessions, one sign-in.** `HybridApiService` logs into *both* backends at
  login and holds two `SessionStore`s (orders = Bearer, wallet = DRF token).
  Losing either session (a 401) clears both and signs the driver out.
- **Mock vs real:** `MockApiService` implements the same interface with in-memory
  data and no HTTP — it backs every widget/unit test and the offline demo.

---

## 2. The two backends

| | Orders API | Wallet / profile API |
|---|---|---|
| Flutter impl | `RestApiService` | `EzzyApiService` |
| Django app | `driver_api` | `ezzy_api` |
| Auth | `Authorization: Bearer <accessToken>` | DRF token |
| Path style | no trailing slash | trailing slash |
| Owns | the frozen app contract (auth, orders, proof/fail/postpone, GPS, push, crash, jobs, returns, cash, daily report) | earnings, COD, settlements, transactions, notifications, profile, availability, hub batches, documents, vehicles, avatar |

> Both `RestApiService` and `EzzyApiService` are *full* `ApiService`
> implementations on their own (each can serve every method if used standalone —
> see §5). In production only `HybridApiService` runs, and it routes each method
> to whichever backend owns it, per the table in §3–§4.

---

## 3. Production endpoint map — Orders API (`driver_api`, Bearer)

Routed by `HybridApiService` to `RestApiService`.

| `ApiService` method | HTTP | Path (under `/api/v1/`) | Purpose |
|---|---|---|---|
| `login` † | POST | `auth/login` | sign in, returns `AuthSession` |
| `logout` | POST | `auth/logout` | revoke refresh token |
| (token refresh, internal) | POST | `auth/refresh` | rotate access/refresh |
| `getOrders` | GET | `driver/orders?from=&to=&cursor=&limit=` | the driver's order list (cursor paged) |
| `updateOrderStatus` | POST | `orders/{id}/status` | start an order (`in_progress` only) |
| `addProofOfDelivery` | POST | `orders/{id}/proof` | deliver: multipart photo (+ OTP, COD/payment, signature, GPS) |
| `addFailureReason` | POST | `orders/{id}/fail` | mark failed (reason, reason code, photo, GPS) |
| `logContactAttempts` | POST | `orders/{id}/contact` | call attempts as evidence (never changes the status) |
| `postponeOrder` | POST | `orders/{id}/postpone` | reschedule to a future time |
| `editOrderLocation` | POST | `orders/{id}/location` | correct the drop-off pin/zone/street/building |
| `parseOrderAddress` | POST | `orders/{id}/parse` | AI address-parse preview (nothing saved) |
| `getOpenJobs` | GET | `driver/jobs` | unassigned jobs the driver may take |
| `getParcelsToReturn` | GET | `driver/returns` | parcels to hand back to the hub |
| `handInParcel` | POST | `driver/returns/{taskNumber}/hand-in` | confirm a return handed in |
| `getCashSummary` | GET | `driver/cash` | cash-in-hand reconciliation |
| `dailyReport` | GET | `driver/reports/daily?date=YYYY-MM-DD` | end-of-day summary text |
| `sendLocation` | POST | `driver/location` | GPS ping (≤1/min on duty) |
| `registerDevice` | POST | `driver/devices` | register FCM push token |
| `reportError` | POST | `app/errors` | crash/error report (auth optional) |

† `HybridApiService.login` calls this **and** the wallet login; a non-`driver`
role, or a wallet-login failure, rolls back the orders sign-in.

---

## 4. Production endpoint map — Wallet / profile API (`ezzy_api`, DRF token, trailing `/`)

Routed by `HybridApiService` to `EzzyApiService`.

| `ApiService` method | HTTP | Path (under `/api/v1/`) | Purpose |
|---|---|---|---|
| `login` (second half) | POST | `driver/login/` | open the wallet session |
| `logout` | POST | `driver/logout/` | end the wallet session |
| `takeJob` | POST | `driver/tasks/{taskId}/accept/` | claim an open job |
| `getEarningsSummary` | GET | `driver/dashboard/` (+ `driver/performance-metrics/`) | wallet + stats hero figures |
| `getTransactions` | GET | `driver/transactions/` | earnings ledger |
| `getTransaction` | GET | `driver/transactions/{code}/` | one transaction |
| `getSettlements` | GET | `driver/settlements/` | settlement list |
| `getSettlement` | GET | `driver/settlements/{code}/` | one settlement |
| `getNotifications` | GET | `driver/notifications/` | in-app notifications |
| `markNotificationsRead` | POST | `driver/notifications/mark-read/` | mark read (all or by id) |
| `getProfile` | GET | `driver/profile/` | driver profile |
| `setAvailability` | PATCH | `driver/status/` | on/off duty / availability |
| `getPendingCod` ‡ | GET | `driver/cod/pending/` | COD owed (cash portion) |
| `submitCod` | POST | `driver/cod/submit/` | settle one task's COD |
| `submitCodBulk` | POST | `driver/cod/submit-bulk/` | settle several at once |
| `getHubBatches` | GET | `driver/hub-batches/` | hub pickup batches |
| `getHubBatch` | GET | `driver/hub-batches/{id}/` | one batch |
| `acceptHubBatch` | POST | `driver/hub-batches/{id}/accept/` | accept a batch |
| `updateHubBatchStatus` | POST | `driver/hub-batches/{id}/status/` | advance a batch |
| `uploadDocument` | POST | `driver/documents/upload/` | ID/licence docs (multipart) |
| `addVehicle` | POST | `driver/vehicles/` | add a vehicle |
| `updateVehicle` | PATCH | `driver/vehicles/{id}/` | edit a vehicle |
| `uploadAvatar` | POST | `driver/avatar/` | profile photo (multipart) |
| `taskNumberFor` (internal) | GET | `driver/tasks/{id}/` | resolve a numeric id → task number (see §5) |

‡ `getPendingCod` merges the wallet's pending amount with the orders API's
`driver/cash` hand-in so the figure shows the **cash** portion only.

---

## 5. Cross-cutting behaviour

- **Order id translation (`_number`).** The orders API names an order by its task
  number (e.g. `DLT-…`). A change saved offline by an older app version may hold a
  numeric id instead; `HybridApiService._number()` looks the task number up via the
  wallet's `driver/tasks/{id}/` before calling the orders API, so an unsent
  delivery is never lost.
- **Standalone alternate paths.** Because each impl is a complete `ApiService`:
  - `RestApiService` *also* implements the wallet methods against `driver_api`
    (`driver/dashboard`, `driver/transactions`, `driver/cod/*`, `driver/hub-batches`,
    `driver/vehicles`, `driver/avatar`, … — no trailing slash). These are only used
    if `RestApiService` runs alone, not in the Hybrid.
  - `EzzyApiService` *also* implements order operations against `ezzy_api`
    (`driver/tasks/`, `driver/tasks/{id}/status/`, `/complete/`, `driver/location/`,
    `driver/device-token/`). Also standalone-only.
- **Offline queue.** Mutating order calls can be queued and replayed
  (`lib/services/offline_queue.dart`); the id-translation above exists for exactly
  that replay case.
- **Auth headers.** Orders API → `Authorization: Bearer <accessToken>` (refresh via
  `auth/refresh`). Wallet API → DRF token. A 401 from either triggers
  `onUnauthorized`, clears both `SessionStore`s and signs out.

---

## 6. Admin JSON API (not called by the driver app)

`driver_api` also serves a staff-auth admin surface for the future native Flutter
admin app (fast-follow F-5) — **no driver-app client calls these**:

`admin/orders` (list/stage-create), `admin/orders/{id}` (get),
`admin/orders/{id}/{assign,unassign,cancel,handover-code}`, `admin/drivers`,
`admin/drivers/{id}/sign-out`, `admin/errors`, and `proofs/{token}` (signed proof
photo). All gated by `IsAppStaff`.

---

## 7. Quick reference — files

| Concern | File |
|---|---|
| Interface (all methods + data types) | `lib/services/api_service.dart` |
| Production router (two backends) | `lib/services/hybrid_api_service.dart` |
| Orders API client (Bearer) | `lib/services/rest_api_service.dart` |
| Wallet API client (DRF token) | `lib/services/ezzy_api_service.dart` |
| Test/demo client (no network) | `lib/services/mock_api_service.dart` |
| Base URL / build config | `lib/config.dart` |
| Session persistence | `lib/services/session_store.dart` |
| Offline replay | `lib/services/offline_queue.dart` |
| Backend — orders app routes | `ezzydelivery/driver_api/urls.py` |
| Backend — wallet app routes | `ezzydelivery/ezzy_api/urls.py` |
