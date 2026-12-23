# EZZY Driver app (Flutter): changes the app needs

What the frozen driver app must change to work against the real EzzyDelivery backend, and
what the server does until it changes. The base contract is the one in
`docs/BACKEND_TODO.md` (base URL `https://ezzydelivery.qa/api/v1/`). The
server builds everything in that contract exactly as written. Every addition below is
**optional on the wire**: an app that ignores it keeps working, except where a row says
the server refuses with 422.

> Reconciliation note (added when planning): this spec was written against the clean
> `/api/v1/` contract and an earlier, simpler build of the app. The app in this repo
> actually talks to the Django EZZY `DeliveryTask` backend through
> `lib/services/ezzy_api_service.dart` (DRF Token auth, trailing-slash paths, COD as an
> integer). It also already has Phase 2/3 features (earnings, COD reconcile,
> notifications, profile, hub batches, scan) that this spec's Section 4 wrongly lists as
> "not in the app". The implementation plan therefore treats this document as an
> **additive feature list** and maps every new field inside `ezzy_api_service.dart` +
> `task_mapper.dart`. See the plan's "Assumptions" section for the wire-field mapping.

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
| `paymentMethod` | `cash` \| `pos` \| `fawran` | Required with `collectedAmount`. |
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

---

## 2. Needed soon (the app works without them, but worse)

| # | Change | Why | Server status |
|---|---|---|---|
| 2.1 | Show the server's `message` from every 4xx response (403, 409, 422). | The server explains every refusal in plain words, such as "This order was cancelled." or "Hand in yesterday's cash before starting new orders." | Always on |
| 2.2 | On 403 or 409 for an order, drop it from the local list and refresh. | 403 means staff gave the order to another driver; 409 "cancelled" means it is gone. | Always on |
| 2.3 | Register the FCM token: `POST /driver/devices` after login and whenever Firebase rotates the token. On a data message `{"type":"orders_changed"}`, refresh the list. | Assignments, reassignments and cancellations reach the phone at once instead of on the next 45 s poll. | Task 12 (needs EZZY's Firebase project) |
| 2.4 | Send GPS with `/proof` and `/fail`: optional fields `lat`, `lng` (decimal degrees). | Evidence of where the parcel was handed over; staff flag deliveries closed more than 5 km from the address. | Tasks 6 and 7 |
| 2.5 | Failure reason code: optional `reasonCode` on `/fail`, one of `customer_not_home`, `address_not_found`, `customer_refused`, `customer_unreachable`, `vehicle_issue`, `wrong_address`, `customer_requested_reschedule`, `cod_amount_dispute`, `other`. Keep sending the free-text `reason` (still required). | Ops sort failed jobs by reason, and the Retry and charge decisions read it. | Task 6 |
| 2.6 | Office note: new `Order.note` (string or null). Show it on the order screen. | Staff send drivers instructions per job ("call before arriving", "gate code 4411"). | Task 3 |
| 2.7 | Photo on a failed attempt: `/fail` also accepts multipart with an optional `photo` (JPEG, up to 10 MB). | A client can require a photo on failure. None does today; when one does, `/fail` without a photo returns 422 with the reason. | Task 6 |
| 2.8 | Customer signature: `/proof` accepts an optional `signature` image file. | A client can require a signature. None does today; when one does, `/proof` without it returns 422. | Task 7 |
| 2.9 | Login screen: label the field "Email or username", and add a "Forgot password?" link to `https://ezzydelivery.qa/password/reset/request/`. | 9 of 17 active drivers have no password set yet. The link sets one using a WhatsApp code. | Task 2 (login), reset page already live |
| 2.10 | Contact log: new `POST /orders/{id}/contact` (details below). Evidence only; it never changes the order's status. | Proof that the driver tried to reach the customer, with call length, for disputes and SLA claims. | Requested |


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

Server status: Requested.

---

## 3. Wire details the app must get right

- **Paths have no trailing slash.** `POST /api/v1/driver/location/` (with a slash) is the
  old web app's endpoint and answers in a different format. Use exactly the paths in
  `BACKEND_TODO.md`.
- **Every timestamp you send** (`at`, `scheduledAt`, `from`, `to`) must carry `Z` or an
  offset, e.g. `2026-12-20T14:30:00+03:00`. Times with no offset are rejected with 422.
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
