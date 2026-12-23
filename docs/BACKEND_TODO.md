# Backend TODO — EZZY Delivery API

Handoff spec for the Django backend that the (frozen) Flutter driver app calls.
Derived from [API.md](API.md), [GAPS.md](GAPS.md) and `lib/config.dart`.

- **Project:** same existing Django project (serves the admin dashboard), new app `driver_api` under `/api/v1/`.
- **Domain:** https://ezzydelivery.qa (HTTPS only), existing nginx → gunicorn → Django on Hostinger VPS.
- **Driver app base URL:** `https://ezzydelivery.qa/api/v1/`
- **No customer app.** Only web surface is the admin dashboard (Django now → native Flutter later).

## Implementation status — audited 2026-12-23

Audited the live `driver_api` app in the Django repo (`ezzydelivery/driver_api/`)
against this spec. **All BLOCKING (B-1…B-8) and FAST-FOLLOW (F-1…F-6) items are
implemented in code with real view bodies (not stubs), and the 10 enforcement
rules are covered by `driver_api/tests_enforcement.py`.** No backend *coding* is
blocking launch. What remains is deploy/ops, plus two optional spec-literalism
decisions.

### Outstanding — deploy / ops (the real remaining work)
- [ ] **Confirm nginx + Let's Encrypt SSL are live** on https://ezzydelivery.qa.
      `deploy/nginx-ezzydelivery.conf` has `listen 443 ssl` + letsencrypt, but the
      live state can't be verified from the repo. [B-7, rule 9]
- [ ] **Add the APK download block** — `location = /downloads/ezzy-driver.apk` is
      absent from `deploy/nginx-ezzydelivery.conf`. [B-7]
- [ ] **Provision the FCM service account** (`FCM_SERVICE_ACCOUNT_FILE` +
      `FCM_PROJECT_ID` env). Push code is complete but dormant (`push_enabled()`
      returns false) until these are set. [F-1]
- [ ] **Create the rate-limit cache table in production:**
      `python manage.py createcachetable ezzy_ratelimit_cache`. Without it the
      login/refresh/location/error rate-limits silently no-op (DatabaseCache,
      `settings.py:468-499`). ⚠️ a security control that fails quietly. [rule 7]
- [ ] (Minor) `client_max_body_size` is `4G` globally — fine for ≤10 MB proofs,
      but looser than the spec's `12M`. [B-7]

### Outstanding — optional code (literal-spec deviations; all currently compliant via allowed alternatives)
- [ ] **Password hashing** is Django PBKDF2, not argon2/bcrypt as rule 7 names.
      Add `PASSWORD_HASHERS` + `argon2-cffi`, or sign off on PBKDF2. Existing
      hashes migrate on next login. [B-1, rule 7]
- [ ] **Proof storage** is a signed/protected `/media` path (`proofs.py`,
      `X-Accel-Redirect`), not S3/GCS. Rule 10 explicitly permits this — only act
      if deliverable 5's literal "object storage" is a hard requirement.
- [ ] (Optional) EXIF-strip on proof uploads (rule 10, conditional on privacy).
- [ ] (Optional) Daily report is deterministic text, not AI-generated
      (F-3 allows "if you use AI").

### Implemented beyond this spec (awareness — extra surface to maintain/secure)
Not in the frozen-app contract this spec enumerates, but present and tested:
`/orders/{id}/location` (drop-off pin correction), `/orders/{id}/parse` (AI address
parse), `/driver/jobs`, `/driver/returns` + `/hand-in`, `/driver/cash`, and a full
COD/payment settlement at delivery (signature, refund, ledger posting). Order JSON
is richer than the model below (`collect`, `refund`, `note`, `card`, structured
`place`/`store` blocks).

---

The original handoff spec follows. Paste the block below into the backend's coding agent.

---

````text
You are building the Django backend for the EZZY Delivery platform. A Flutter driver
app (Android/iOS) is already built and FROZEN — do NOT change its contract. Your job
is to implement the REST API it calls, inside our EXISTING Django project, and deploy
it on our existing Hostinger VPS.

## Direction / roadmap (affects how you design, not the app contract)
- There is NO customer app and no customer-facing API — do not build one.
- The ONLY web surface is the admin/dispatcher dashboard, currently a Django
  (server-rendered) dashboard. It stays as the working admin for first launch.
- We will LATER replace that admin dashboard with a NATIVE FLUTTER admin app.
  So: keep the Django dashboard for now, but design so every admin capability can
  ALSO be exposed over a JSON API (fast-follow) for the future Flutter admin app.
  Do not couple core logic to HTML views — put it in services/serializers the admin
  dashboard and the future API both call. The backend is API-FIRST.

## Deployment context (do not deviate)
- One Django project (the same one serving our admin dashboard). Add the driver API
  as a new app, e.g. `driver_api`, mounted under `/api/v1/`:
      path("api/v1/", include("driver_api.urls"))
- Domain: https://ezzydelivery.qa  (HTTPS only — no plain HTTP).
- Served by the existing nginx → gunicorn → Django. No new subdomain, no new service.
- The driver app's base URL is:  https://ezzydelivery.qa/api/v1/
  Every path below is relative to that base, e.g. the app calls
  POST https://ezzydelivery.qa/api/v1/auth/login

## Global contract
- JSON request/response bodies unless noted. All timestamps are UTC ISO-8601.
- Every endpoint EXCEPT /auth/login and /auth/refresh requires:
      Authorization: Bearer <accessToken>
- Errors use the correct HTTP status and a body of exactly: {"message": "human readable"}
  Statuses: 400/422 validation, 401 bad/expired token, 403 not your order,
  404 not found, 409 conflict, 5xx server error.

## PART 1 — Endpoints the frozen driver app calls (implement EXACTLY)

AUTH
  POST /auth/login     body {email, password}      -> AuthSession
  POST /auth/refresh   body {refreshToken}          -> AuthSession (NEW refresh token too)
  POST /auth/logout    body {refreshToken}          -> 204

ORDERS
  GET  /driver/orders?from=&to=&cursor=&limit=      -> {orders:[Order], nextCursor: string|null}
  POST /orders/{id}/status    body {status:"in_progress"}  -> Order
  POST /orders/{id}/proof     multipart, field `photo` (JPEG), optional text fields
                              `receivedBy` and `otp`       -> Order (status delivered, proofUrl set)
  POST /orders/{id}/fail      body {reason}                -> Order
  POST /orders/{id}/postpone  body {scheduledAt}           -> Order
  GET  /driver/reports/daily?date=YYYY-MM-DD        -> {report: string}

DRIVER / DEVICE / TELEMETRY
  POST /driver/location  body {lat,lng,accuracy,at} -> 204  (sent <=1/min while on duty)
  POST /driver/devices   body {token, platform}     -> 204  (FCM push token)
  POST /app/errors       body {message,stack,platform,at} -> 204
                         (auth OPTIONAL here; rate-limit; PERSIST for later viewing — gap B13)

## Data models

AuthSession:
{ "user": {"id":"u1","name":"Alex Ray","email":"driver@3pl.com","role":"driver","phone":"+1555..."},
  "accessToken":"...", "refreshToken":"...", "expiresAt":"2026-12-20T10:00:00Z" }

Order:
{ "id":"ORD-001",
  "recipient": {"name":"John Doe","phone":"+15550000001"},
  "dropoff": {"address":"123 Maple Street","city":"Springfield","zip":"12345",
              "location":{"lat":39.78,"lng":-89.65},
              "window":{"start":"...","end":"...","label":null}},
  "pickup":  {"address":"100 Main St","city":"Springfield","zip":"12345","location":null,
              "window":{"start":"...","end":"..."}},
  "status":"pending",
  "items":[{"name":"Large Box","quantity":1}],
  "completedAt":null, "failureReason":null, "proofUrl":null,
  "updatedAt":"2026-12-19T07:00:00Z" }

status is one of: pending, in_progress, delivered, failed, postponed.

## Server-side rules you MUST enforce (the app can be bypassed — gap A16)
1. Ownership: a driver may only read/change orders assigned to them. Take the driver
   ID from the token, NEVER from the request. Return 403 otherwise.
2. Allowed status transitions only:
     pending -> in_progress -> delivered | failed
     pending | in_progress | postponed -> postponed
     postponed -> in_progress
   Anything else -> 409. delivered and failed are FINAL for drivers.
3. Delivered ONLY via /proof with a real image (validate type and size, e.g. <=10 MB).
   /status must NOT accept "delivered" or "failed".
4. Failure needs a reason: non-empty, <=1000 chars.
5. Postpone: scheduledAt must be in the future and within ~60 days.
6. Idempotent retries: the app may resend a change after a timeout. Sending the same
   final state twice must succeed or return the current order — never duplicate.
7. Tokens: short-lived access tokens (e.g. 15 min); refresh tokens rotate and are
   revoked on logout. Hash passwords with bcrypt/argon2. Rate-limit /auth/login.
8. DB access only on the server, via the ORM / parameterised queries — never
   string-built SQL. DB creds and any AI/FCM keys live in server env vars only.
9. HTTPS only.
10. Uploads: store proof photos in object storage (S3/GCS/Firebase Storage — gap B3)
    or a protected /media path, and return a URL that is signed or behind auth.
    Strip EXIF location data if privacy requires it.

## OTP at handover (gap B12)
- The SERVER decides which orders require a delivery code. When an order requires one,
  validate the `otp` text field sent with /proof and return 422 {"message":...} if it
  is wrong or missing. Orders that don't require a code ignore the field.

## Daily report (gap A14)
- GET /driver/reports/daily returns {report: string}. If you use an AI provider to
  generate it, the API KEY stays on the SERVER (env var) — it must never reach the app.

## Push notifications — SERVER side (gap B6)
- When an order is assigned, changed, or cancelled, send an FCM DATA message
  (e.g. {"type":"orders_changed"}) to that driver's registered device tokens. The app
  refreshes its list on receipt. Tokens arrive via POST /driver/devices.
- You need a Firebase project and a server-side service-account credential (env var /
  secret file on the VPS, never in any app). Store device tokens per driver; prune
  tokens FCM reports as stale.

## PART 2 — Backend-only work NOT called by the frozen app (still required)

ADMIN / DISPATCHER (gap B8) — the Django dashboard already lets staff create and
assign orders; that is the interim admin and is sufficient for launch. Required work:
- Make sure the Order model the dashboard manages maps EXACTLY to the Order JSON the
  driver API serializes (see Data models): recipient name+phone, pickup & dropoff
  address/city/zip + optional lat/lng, pickup & dropoff time windows, items[],
  the 5-value status enum, completedAt/failureReason/proofUrl, updatedAt — and a
  DRIVER ASSIGNMENT field (so the token-based ownership rule works). Add/migrate any
  missing fields.
- Creating/assigning/cancelling/reassigning an order must trigger the FCM push to the
  affected driver (fast-follow F-1).
- FAST-FOLLOW (F-5): expose the admin capabilities as a staff-auth JSON API
  (/api/v1/admin/…) for the future native Flutter admin app: order list/create/assign/
  cancel/reassign, driver management, view proof photos, view driver locations, view
  crash reports. No customer endpoints.

ACCOUNTS & PASSWORD RESET (gap B2) — the app has login/refresh/logout; the backend
still needs real account management:
- Real driver accounts with hashed passwords (bcrypt/argon2).
- A password-reset flow (request + confirm). The current driver app does NOT call
  these endpoints, so design them for staff/admin or a web reset page; do not assume
  the mobile app will invoke them.

CRASH REPORT INGEST (gap B13)
- Persist POST /app/errors payloads (rate-limited, auth optional) somewhere staff can
  review them. Swapping to Sentry later is fine, but store them now.

## nginx (add to the EXISTING ezzydelivery.qa server block)
- client_max_body_size 12M;   # proof photos up to 10 MB
- Serve the driver APK as a download (we distribute by sideload for now):
    location = /downloads/ezzy-driver.apk {
        alias /srv/ezzy/downloads/ezzy-driver.apk;
        types { } default_type application/vnd.android.package-archive;
        add_header Content-Disposition 'attachment; filename="ezzy-driver.apk"';
    }
  NOTE: the APK download link can live on a simple page in the Django admin dashboard
  for now; keep it a plain static download so it can move later.

## PART 3 — Launch sequencing: BLOCKING vs FAST-FOLLOW

BLOCKING (the driver app cannot do its core job without these — ship first):
- B-1  Auth: /auth/login, /auth/refresh, /auth/logout + real accounts, password
       hashing (bcrypt/argon2), rate-limited login.  [rule 7]
- B-2  GET /driver/orders with paging + ownership from the token.  [rule 1]
- B-3  POST /orders/{id}/status (in_progress only) with transition enforcement +
       idempotent retries.  [rules 2, 6]
- B-4  POST /orders/{id}/proof: multipart image, object storage, returns proofUrl;
       /status must reject delivered/failed.  [rules 3, 10]
- B-5  POST /orders/{id}/fail (reason) and /orders/{id}/postpone (future date).
       [rules 4, 5]
- B-6  Confirm the EXISTING Django admin dashboard can create + assign orders to a
       driver in the driver_api data model (recipient phone, pickup/dropoff coords,
       time windows, items, status enum, driver assignment). Interim admin for launch
       — build no new admin UI now. If the current Order model is missing fields the
       driver API needs, add + migrate them.  [B8 minimal slice]
- B-7  HTTPS live on ezzydelivery.qa + nginx client_max_body_size 12M + APK download.
       [rule 9]
- B-8  Stub the remaining app-called endpoints to 204 from day one so the FROZEN app
       never errors: POST /driver/location, POST /driver/devices, POST /app/errors.
       (Accept and no-op/store; full handling is fast-follow.)

FAST-FOLLOW (app degrades gracefully without these — ship soon after):
- F-1  FCM push on order create/assign/change/cancel. App polls every 45s meanwhile,
       so this is not blocking.  [B6]
- F-2  OTP validation on /proof (only if some orders require a delivery code).  [B12]
- F-3  GET /driver/reports/daily (server-side AI, key stays on server). App shows a
       local summary if absent.  [A14]
- F-4  Real dispatch handling of /driver/location (live map). Day-one it only needs
       to accept 204.  [B4]
- F-5  Full admin/dispatcher JSON API (/api/v1/admin/…) for the future native Flutter
       admin app, beyond the minimal create/assign in B-6. No customer endpoints. [B8]
- F-6  Password-reset flow + persisting /app/errors for staff review.  [B2, B13]

Rule of thumb: an endpoint the frozen app calls must at least return a valid response
on day one (hence B-8). "Fast-follow" means upgrading the behaviour behind it, not
leaving the route missing.

## Deliverables
1. Django app `driver_api`: models/serializers/views/urls for every PART 1 endpoint.
2. JWT (or equivalent) auth with access/refresh rotation + logout revocation.
3. All 10 enforcement rules implemented and covered by tests.
4. OTP validation on /proof (server decides which orders need it).
5. Object storage for proof photos.
6. FCM push on order create/assign/change/cancel, with device-token storage.
7. Order-model alignment + migrations so the existing admin dashboard and the driver
   API share one correct Order shape (incl. driver assignment).
8. Account management + password-reset flow; crash-report persistence.
9. Migrations + a seed command/fixtures for a test driver and orders.
10. nginx snippet applied; confirm SSL covers ezzydelivery.qa.
11. (Fast-follow) staff-auth admin JSON API for the future Flutter admin app.

Start by proposing the models and driver_api/urls.py and the Order-model alignment,
then implement endpoint by endpoint with tests, BLOCKING items first. Ask before
changing anything outside driver_api or before migrating existing admin models.
````
