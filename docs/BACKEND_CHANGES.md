# EZZY Driver app (Flutter): changes the app needs

> **Reconciliation note (added when planning, 2026-12-21):** This is the authoritative
> spec, received from the backend build. It describes the clean `/api/v1/` contract
> (no trailing slash, the full error-message set, signed `proofUrl`s, refresh tokens).
> The app in this repo currently talks to the Django EZZY `DeliveryTask` backend through
> `lib/services/ezzy_api_service.dart` (DRF Token, **trailing-slash** paths, integer COD),
> and already has Phase 2/3 features (earnings, COD reconcile, notifications, profile,
> hub batches, scan) that this spec's Section 4 lists as "not in the app". The plan
> therefore (a) implements every behaviour below additively, (b) keeps Phase 2/3, and
> (c) isolates the wire contract in `ezzy_api_service.dart` + `task_mapper.dart` so moving
> to the no-trailing-slash clean paths/field names is a one-file switch. Internal
> references to `docs/superpowers/plans/BACKEND_TODO.md`, `2026-12-20-driver-api.md` and
> `docs/driver-app/FLUTTER_TODO.md` are backend-repo paths; the base contract in THIS repo
> is `docs/BACKEND_TODO.md`.

What the frozen driver app must change to work against the real EzzyDelivery backend, and
what the server does until it changes. The base contract is the one in
`docs/superpowers/plans/BACKEND_TODO.md` (base URL `https://ezzydelivery.qa/api/v1/`). The
server builds everything in that contract exactly as written. Every addition below is
**optional on the wire**: an app that ignores it keeps working, except where a row says
the server refuses with 422.

Server status refers to the backend plan
`docs/superpowers/plans/2026-12-20-driver-api.md` ("Task N").

---

## 0. To-do prompt for the Flutter coding agent

The paste-ready prompt is in `docs/driver-app/FLUTTER_TODO.md`. Copy this file into the
Flutter app repo as `docs/BACKEND_CHANGES.md` first: the prompt points to sections 1 to 5
below.

---

## 1. Launch-blocking: money at the door

In the last 30 days, 64% of EZZY jobs carried cash on delivery (COD), and 9% of
collections were paid by Fawran (bank transfer) instead of cash. The frozen contract has
no amount and no payment method, so the server **cannot** close a COD job from the current
app.

**Until the app changes,** `POST /orders/{id}/proof` on a job with money due returns:

```
422 {"message": "Collect 250.00 QAR. This version of the app cannot record payments — update the app."}
```

### 1a. Show the amount to collect (read)

New field on every `Order`:

```json
"collect": {"amount": "250.00", "cod": "250.00", "fee": "0.00", "currency": "QAR"}
```

- `null` when nothing is due at the door.
- `amount` is the one figure the driver asks the customer for. `cod` is the seller's
  money and `fee` is EZZY's delivery fee. The driver never needs the split; show
  **"Collect 250.00 QAR"** on the order card and the delivery screen.
- Amounts are decimal **strings** with two places. Never parse them into a float for
  display or for sending back.

Server status: Task 3.

### 1b. Record what was collected (write)

New optional multipart fields on `POST /orders/{id}/proof`:

| Field | Type | Rule |
|---|---|---|
| `collectedAmount` | decimal string, e.g. `"250.00"` | Required when `collect` is not null. What the customer actually paid. It may be less than `amount` (partial payment) and is capped server-side at 110% of the COD. |
| `paymentMethod` | `cash` \| `pos` \| `fawran` | Required only when `collectedAmount` is above 0. If it is sent with `"0.00"` (or with a refund only) it must still be one of the three. |
| `paymentSplit` | JSON string, e.g. `{"cash":"200.00","fawran":"50.00"}` | Only when the customer paid two ways. Keys from the three methods above; the values must add up to `collectedAmount`. |
| `paymentReference` | string, at most 100 chars | Ask for it when the method is `pos` or `fawran`. It is the transfer or terminal reference finance uses to match the bank statement. |
| `feeUnpaidReason` | `seller_pays` \| `customer_refused` | Only when `collect.fee` > 0 and the customer did not pay the fee. |

Server status: Task 8.

### 1c. Refund at a return pickup (rare)

On a return collection, the driver sometimes hands the customer a refund. New field on
`Order`: `"refund": {"amount": "120.00", "currency": "QAR"}`, or `null`. When it is not null,
`/proof` needs `refundPaid=true` and `refundAmount="120.00"`. Without them the server
returns 422. There were 4 return collections in the last 30 days.

Server status: Task 8.

### 1d. Every refusal `/proof` can now return

Show the `message` as it comes (2.1). The texts below are copied from the server code;
amounts are filled in per order.

**409 — the order is still there; do not drop it from the list:**

| Message | When |
|---|---|
| `Start the order before delivering it.` | The order was never started (`pending`), or it is postponed to a later time. Start it (`POST /orders/{id}/status`) first. |
| `This order is already failed.` | A failed attempt was already recorded. |
| `This order already has a part payment recorded. Ask operations to record the rest.` | A part payment is already booked and `collectedAmount` is above 0. Operations record the rest from the web desk. |

A `/proof` retry after a delivery that already went through returns **200** with the
delivered order and changes nothing, whatever the retry sends.

**422 — money (fix what the driver entered and send again):**

| Message | When |
|---|---|
| `Collect 250.00 QAR. This version of the app cannot record payments — update the app.` | Money is due and neither `collectedAmount` nor `refundPaid` was sent (an app without 1b). |
| `Pay the customer the 120.00 QAR refund. This version of the app cannot record refunds — update the app.` | A refund is due and no payment fields were sent (an app without 1c). |
| `Enter the amount the customer paid. If they paid nothing, report a failed delivery instead.` | COD is due and `collectedAmount` is `0.00` or missing (for example only `refundPaid` was sent). |
| `Nothing is due on this order now. Refresh it and try again.` | Nothing is due any more (the office changed the order) but `collectedAmount` is above 0. Refresh the order. |
| `Pay the customer the 120.00 QAR refund and record it before delivering.` | A refund is due and `refundPaid` is not `true`. |
| `collectedAmount must be an amount like 250.00.` | Not a number, negative, more than two decimals, or above 100000. |
| `paymentMethod must be cash, pos or fawran.` | Missing while `collectedAmount` is above 0, or any other value. |
| `paymentSplit must be like {"cash":"200.00","fawran":"50.00"} and add up to collectedAmount.` | Not that JSON shape, an unknown method, or the legs do not add up. |
| `paymentReference can be at most 100 characters.` | Longer than 100 characters. |
| `feeUnpaidReason must be seller_pays or customer_refused.` | Any other value. |
| `refundPaid must be true or false.` | Any other value. |
| `Enter the refund you paid the customer.` | `refundPaid` is `true` but `refundAmount` is missing, 0, or not an amount up to 10000. |

**422 — delivery code.** Staff can give an order a 4-digit code that the customer
receives; the driver then has to send it as the optional `otp` field on `/proof`:

| Message | When |
|---|---|
| `Enter the delivery code the customer received.` | The order has a code and `otp` was not sent (or blank). |
| `Wrong delivery code.` | `otp` does not match. Each wrong code counts. |
| `Too many wrong codes. Call operations to deliver this order.` | 5 wrong codes were entered; even the right code is refused now. Operations can issue a new code. |

The code is used up only when the delivery is saved. If the right code is sent but the
delivery is refused for another reason (for example a money 422 above), send the same
code again on the next try.

**422 — photo and other fields:** `photo is required.`, `photo must be a photo (JPEG, PNG,
WebP or HEIC) up to 10 MB.` (and the same with `signature`), `receivedBy must be 100
characters or fewer.`, `Send both lat and lng, in decimal degrees.`, and, when a client
requires proof, `<Client> requires proof of delivery. Capture <what> before submitting.`

### 1e. Other server rules the app must know

- **Sign-in limit.** `POST /auth/login` allows 10 attempts per email address in 15 minutes,
  and 20 per minute from one network address. **Every** attempt counts, including
  successful sign-ins. Past the limit the answer is
  `429 {"message": "Too many sign-in attempts. Wait 15 minutes and try again."}`.
  Do not sign in again on every app start; keep the session and refresh it.
- **Blank query values count as not sent.** `?cursor=`, `?limit=`, `?from=&to=` (and
  `?date=` on the daily report) behave exactly like leaving the parameter out. A value
  that is present must still be in the documented format; for example a bare
  `2026-12-20` in `from` is still a 422.
- **`proofUrl` is a signed link that changes on every response** (it carries the time it
  was signed) and works for 7 days. The same photo therefore comes back under a new URL
  each time the order is loaded. Never key a cached photo on the URL: key it on the
  order `id`, and fetch the photo again when the order's `updatedAt` changes. (The
  contract has no proof id field; ask the backend for one if a stable photo key is
  needed.) An expired link returns `404 {"message": "This photo link has expired."}`;
  reload the order to get a fresh one.
- **Crash reports are never refused for a bad optional field.** On `POST /app/errors`, an
  `at` without a time zone, unreadable, or outside the years 2000–2100 is stored as
  "no app time" and the report is still saved (204). Only a missing `message` is a 422.
- **Push token.** `POST /driver/devices` refuses a token with a NUL character:
  `422 {"message": "token must not contain NUL characters."}`.

---

## 2. Needed soon (the app works without them, but worse)

| # | Change | Why | Server status |
|---|---|---|---|
| 2.1 | Show the server's `message` from every 4xx response (403, 409, 422). | The server explains every refusal in plain words, such as "This order was cancelled." or "Cash hand-in overdue … Hand it in to the office to take new orders." | Always on |
| 2.2 | On 403, or on 409 "This order was cancelled.", drop the order from the local list and refresh. Other 409s (see 1d) leave the order in place. | 403 means staff gave the order to another driver; 409 "cancelled" means it is gone. | Always on |
| 2.3 | Register the FCM token: `POST /driver/devices` after login and whenever Firebase rotates the token. On a data message `{"type":"orders_changed"}`, refresh the list. | Assignments, reassignments and cancellations reach the phone at once instead of on the next 45 s poll. | Built (Task 12). Sends nothing until EZZY's Firebase key is installed on the server. The app must use the same Firebase project. Tokens are already accepted and stored. |
| 2.4 | Send GPS with `/proof` and `/fail`: optional fields `lat`, `lng` (decimal degrees). | Evidence of where the parcel was handed over; staff flag deliveries closed more than 5 km from the address. | Tasks 6 and 7 |
| 2.5 | Failure reason code: optional `reasonCode` on `/fail`, one of `customer_not_home`, `address_not_found`, `customer_refused`, `customer_unreachable`, `vehicle_issue`, `wrong_address`, `customer_requested_reschedule`, `cod_amount_dispute`, `other`. Keep sending the free-text `reason` (still required). | Ops sort failed jobs by reason, and the Retry and charge decisions read it. | Task 6 |
| 2.6 | Office note: new `Order.note` (string or null). Show it on the order screen. | Staff send drivers instructions per job ("call before arriving", "gate code 4411"). | Task 3 |
| 2.7 | Photo on a failed attempt: `/fail` also accepts multipart with an optional `photo` (JPEG, up to 10 MB). | A client can require a photo on failure. None does today; when one does, `/fail` without a photo returns 422 with the reason. | Task 6 |
| 2.8 | Customer signature: `/proof` accepts an optional `signature` image file. | A client can require a signature. None does today; when one does, `/proof` without it returns 422. | Task 7 |
| 2.9 | Login screen: label the field "Email or username", and add a "Forgot password?" link to `https://ezzydelivery.qa/password/reset/request/`. | 9 of 17 active drivers have no password set yet. The link sets one using a WhatsApp code. | Task 2 (login), reset page already live |
| 2.10 | Contact log: new `POST /orders/{id}/contact` (details below). Evidence only; it never changes the order's status. | Proof that the driver tried to reach the customer, with call length, for disputes and SLA claims. | Built 2026-12-30, not deployed yet |


### 2.10 Contact log: `POST /orders/{id}/contact`

**Why.** When a customer says "the driver never called" or an order fails as
`customer_unreachable`, ops and clients need proof. The Android app reads the phone's
outgoing call log after the driver taps Call and reports each attempt with its length.
A call longer than 0 seconds shows the customer was reached. This is **informational
dispute/SLA evidence only**: the server must **not** set or advance `task_status` from it.

Body (JSON, same order-action style as `/status` and `/fail`):

| Field | Type | Rule |
|---|---|---|
| `attempts` | `[{"startedAt": "2026-12-23T10:15:00+03:00", "durationSec": 42}]` | Append-only. `startedAt` carries `Z` or an offset (section 3). `durationSec` is 0 or more. |
| `outcome` | string | A hint from the app. The server's recomputed value below is the one that counts. |
| `trackingUnavailable` | bool | `true` when the app could not read the call log (permission denied, or not Android). |

Rules:

- **Idempotent by order + `startedAt`.** A retried or re-sent request must not insert an
  attempt already recorded for that order (the app sends once, best-effort; dedupe still
  matters for duplicate delivery or a later resend). Dedupe on
  `startedAt` within the order; ignore duplicates without an error.
- Attempts are stored append-only. After every request the server **recomputes the order's
  contact summary over all accumulated attempts**, not just the ones in this request:
  - `attempts`: count of stored attempts.
  - `lastCallAt`: latest `startedAt`.
  - `longestDurationSec`: maximum `durationSec`.
  - `outcome`: `contacted` if any stored attempt has `durationSec` > 0; else `non_reachable`
    if there is at least one attempt; else `none`.
  - `trackingUnavailable`: surfaced when tracking was off.
- Because of that rule, a later report with only 0-second calls can never overwrite an
  earlier `contacted`. The per-request `outcome` and `trackingUnavailable` are hints; the
  recomputed summary is authoritative.
- Same 403 / 409 / 422 refusals as the other order actions (rows 2.1 and 2.2).

Response: the updated order JSON, including a new `contact` block:

```json
"contact": {
  "attempts": 2,
  "lastCallAt": "2026-12-23T10:15:00+03:00",
  "longestDurationSec": 42,
  "outcome": "contacted",
  "trackingUnavailable": false
}
```

Server status: built 2026-12-30, not deployed yet (migration `driver_api.0005_contact_log`).

As built: `contact` is `null` until the first report. `trackingUnavailable` stays `true` once any report
had tracking off. Finished orders still accept reports. At most 200 attempts per request, each up to 86400 seconds.

---

## 3. Wire details the app must get right

- **Paths have no trailing slash.** `POST /api/v1/driver/location/` (with a slash) is the
  old web app's endpoint and answers in a different format. Use exactly the paths in
  `BACKEND_TODO.md`.
- **Every timestamp you send** (`at`, `scheduledAt`, `from`, `to`) must carry `Z` or an
  offset, e.g. `2026-12-20T14:30:00+03:00`. Times with no offset are rejected with 422
  (the one exception is the optional `at` on `/app/errors`, see 1e).
- **Order `id`** is the EZZY task number printed on the parcel label, e.g.
  `SEM336-1003-AE155`. Treat it as an opaque string.
- `GET /driver/orders` with no `from`/`to` returns today in Qatar time, plus jobs from
  earlier days that are still open, plus jobs you postponed. `from`/`to` are read as Qatar
  calendar dates.
- `dropoff.zip` and `pickup.zip` carry the **Qatar zone number**, since Qatar has no postal
  codes. `city` carries the area name, such as `Al Sadd`.
- `window` comes from the customer's preferred slot (9 AM–1 PM, 2 PM–6 PM or 6 PM–10 PM,
  Qatar time). With no slot it spans the whole delivery day; `label` names the slot or
  is `null`.
- Postponing to a time later **today** is allowed. The order reads `postponed` until that
  time passes.
- Access tokens last 15 minutes. If a refresh response is lost and the app retries with
  the **same** refresh token within 60 seconds, it still works. Reusing an old refresh
  token after that signs the driver out everywhere.
- Signing in on a second phone signs the first phone out of the app.

---

## 4. Not in the app yet (stays in the EZZY web app for now)

> Reconciliation note: in THIS repo several of these already exist (earnings, COD
> reconcile, hub batches, scan). This section is kept as the spec author wrote it; the
> plan does not act on it and does not remove existing features.

These need product decisions before anyone builds them. Listed so nobody assumes the
Flutter app covers them:

- **On-duty / off-duty switch.** The ops "drivers online" count reads a status the web
  app sets. An app-only driver counts as offline. One possible endpoint:
  `POST /driver/duty {"onDuty": true}`. Not built.
- Cash **hand-in** (COD submission), earnings, payouts and transaction history.
- **First-mile pickups** from sellers, hub batches, store pickup batches and label
  scanning.
- **Partial delivery** (customer keeps some items) and **exchange** jobs. Exchange jobs
  are not sent to the app at all.
- **Returning a parcel to the shipper** at the door ("Returning"). The app's `/fail`
  records a failed attempt; staff then decide on a retry or a return.

---

## 5. Every other message the server can send

Messages for `/proof` are in 1d. These are the rest, copied from the server code. Show each
one as sent (2.1). "Reload" means fetch the order list again.

**Sign-in and session**

| Status | Message | What the app does |
|---|---|---|
| 422 | `Enter your email and password.` | Stay on sign-in. |
| 401 | `Wrong email or password.` | Stay on sign-in. |
| 403 | `This account cannot use the EZZY apps.` | Stay on sign-in. The account is not a driver or staff account. |
| 403 | `Your driver account is not approved yet.` | Stay on sign-in. |
| 403 | `Your account is verified, but full app access has not been switched on yet. Browse the opportunities below and let us know what you can work.` | Stay on sign-in. This text is shared with the web app, so "below" refers to a web page. Show it anyway, or add "Contact operations." |
| 429 | `Too many sign-in attempts. Wait 15 minutes and try again.` | 10 tries per email in 15 minutes, 20 a minute per network address. |
| 429 | `Too many requests. Wait a minute and try again.` | `/auth/refresh`, more than 60 a minute from one network address. Wait, then retry. |
| 401 | `Sign in to continue.` | No bearer token was sent. Go to sign-in. |
| 401 | `Your session has expired. Sign in again.` | Refresh once; if the refresh fails, go to sign-in. Also sent after signing in on another phone. |
| 401 | `Your account can no longer use the app. Contact operations.` | The account was switched off. Go to sign-in and show it; do not retry. |

**Any order action** (`/status`, `/proof`, `/fail`, `/postpone`)

| Status | Message | What the app does |
|---|---|---|
| 404 | `Order not found.` | Drop the order and reload. |
| 403 | `This order is not assigned to you.` | Drop the order and reload. Staff gave it to another driver. |
| 409 | `This order was cancelled.` | Drop the order and reload. |
| 409 | `The office changed this order. Refresh and try again.` | Keep the order, reload, and let the driver try again. |

**Order list** (`GET /driver/orders`)

| Status | Message |
|---|---|
| 422 | `limit must be between 1 and 100.` |
| 422 | `cursor is not valid. Load the list again without it.` Reload from the first page. |
| 422 | `from must be before to.` |
| 422 | `from must be a date and time with a time zone, e.g. 2026-12-20T14:30:00Z.` (same for `to`) |

**Start** (`POST /orders/{id}/status`). Every 409 here keeps the order in the list.

| Status | Message |
|---|---|
| 422 | `status must be "in_progress".` |
| 422 | `Use /proof to deliver and /fail to report a failed delivery.` (status `delivered` or `failed` sent) |
| 422 | `Use /postpone to postpone an order.` (status `postponed` sent) |
| 409 | `This order is already delivered.` / `This order is already failed.` |
| 409 | Cash-limit and overdue-parcel refusals, the same texts the web app shows, e.g. `Cash hand-in overdue — <amount> was due by 12:00 PM on <day>. Hand it in to the office to take new orders.` They vary, so show them as sent. |
| 409 | Status-flow refusals, e.g. `This task is already <status>. Reload the app to see where it stands.` Reload. |

**Failed delivery** (`POST /orders/{id}/fail`)

| Status | Message |
|---|---|
| 422 | `reason is required (up to 1000 characters).` |
| 409 | `Start the order before reporting a failed delivery.` |
| 409 | `This order is already delivered.` / `This order is already finished.` |
| 422 | `<Client> requires proof of delivery. Capture <what> before submitting.` (the client requires a photo on failure) |
| 422 | `Send both lat and lng, in decimal degrees.` |

An unknown `reasonCode` is not refused: it is saved as `other`.

**Postpone** (`POST /orders/{id}/postpone`)

| Status | Message |
|---|---|
| 422 | `scheduledAt must be in the future.` |
| 422 | `scheduledAt can be at most 60 days ahead.` |
| 422 | `scheduledAt must be a date and time with a time zone, e.g. 2026-12-20T14:30:00Z.` |

**Daily report** (`GET /driver/reports/daily`)

| Status | Message |
|---|---|
| 422 | `date must be YYYY-MM-DD.` |
| 422 | `date cannot be in the future.` |

The report is plain text built on the server from the day's jobs. No AI key is involved.

**Telemetry**

| Endpoint | Status | Message | What the app does |
|---|---|---|---|
| `/driver/location` | 422 | `Send lat, lng, accuracy and at.` | Fix the payload. |
| `/driver/location` | 429 | `Too many location updates.` | More than 12 a minute per driver. Send at most one a minute. |
| `/driver/devices` | 422 | `token must be 1 to 512 characters.` / `token must not contain NUL characters.` / `platform must be android or ios.` | Fix the payload. |
| `/app/errors` | 422 | `message is required.` | Fix the payload. |
| `/app/errors` | 429 | `Too many error reports.` | More than 30 an hour per network address. Drop the report; never retry in a loop. |
