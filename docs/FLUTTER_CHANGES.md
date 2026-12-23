# EZZY Driver app (Flutter): changes the app needs

What the frozen driver app must change to work against the real EzzyDelivery backend, and
what the server does until it changes. The base contract is the one in
`docs/superpowers/plans/BACKEND_TODO.md` (base URL `https://ezzydelivery.qa/api/v1/`). The
server builds everything in that contract exactly as written. Every addition below is
**optional on the wire**: an app that ignores it keeps working, except where a row says
the server refuses with 422.

Server status refers to the backend plan
`docs/superpowers/plans/2026-12-20-driver-api.md` ("Task N").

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



# EZZY Driver app (Flutter): to-do prompt

Paste the block below into the Flutter driver app's coding agent. It is the counterpart of
`docs/superpowers/plans/BACKEND_TODO.md`, which was the prompt for the backend.

Before pasting, copy `docs/driver-app/FLUTTER_CHANGES.md` into the Flutter app repo as
`docs/BACKEND_CHANGES.md`. The prompt points to its sections 1 to 5 for every field, rule
and server message. Both files were checked against the server code on 2026-12-21.

Not on the server yet, and needed before the app can be fully tested:
- EZZY's Firebase project. The server needs its key file. The app needs
  `google-services.json` and `GoogleService-Info.plist` from the same project. Until
  then push sends nothing, and the app falls back to its 45-second poll.
- A demo driver account. The office creates it with the `seed_driver_app_demo` command
  once the owner approves a live run.

````text
You are updating the EZZY Driver app (Flutter, Android and iOS). Its backend is built at
https://ezzydelivery.qa/api/v1/ and implements the existing contract in API.md exactly.
The backend added some OPTIONAL fields and rules. Read docs/BACKEND_CHANGES.md
(sections 1 to 5) before you start: it lists every field, rule and server message.

Ground rules
- Do not change any existing request or response shape. Add only what this list names.
- Every new response field can be missing or null. Parse defensively.
- Money amounts are decimal STRINGS with two places ("250.00"). Never turn them into
  doubles, and send them back as strings.
- On every 4xx, show the server's `message` exactly as sent. It is written for drivers.
- Paths have no trailing slash. Every timestamp you send carries Z or an offset.
- Test only with the demo driver account the EZZY office gives you, never on real
  customer orders.
- Update API.md and add tests for each change. Ask before changing anything outside
  this list.

Work in this order. Ship 1 and 2 together: without them the app cannot close a
cash-on-delivery job.

1. MONEY AT THE DOOR (blocks launch; section 1)
   a. Parse `collect` and `refund` on Order. When `collect` is not null, show
      "Collect <amount> QAR" on the order card and on the delivery screen.
   b. Delivery screen, when `collect` is not null: ask what the customer paid
      (`collectedAmount`, prefilled with `collect.amount`, editable for a part payment)
      and how (`paymentMethod`: cash, pos or fawran). Allow a two-way payment with
      `paymentSplit`; its parts must add up to `collectedAmount`. Ask for
      `paymentReference` when the method is pos or fawran. When `collect.fee` is above
      0, offer "Customer did not pay the fee" (`feeUnpaidReason`: seller_pays or
      customer_refused). If the customer paid nothing, send the driver to Fail instead.
   c. When `refund` is not null, the driver confirms the refund was handed over: send
      `refundPaid=true` and `refundAmount`.
   d. Send all of these as extra multipart text fields on POST /orders/{id}/proof.
   e. Handle every /proof answer in section 1d. On 422, stay on the screen so the
      driver can correct the entry. On 409, show the message and keep the order in the
      list. A retry of a delivery that already went through returns 200: treat it as
      success.
   f. Delivery code: always offer an optional "Delivery code" field (`otp`). On 422
      "Enter the delivery code the customer received." or "Wrong delivery code.",
      focus that field. If the code was right but the delivery was refused for another
      reason, keep the code and send it again with the next try.

2. ERRORS AND SESSIONS (sections 2.1, 2.2, 3 and 5)
   a. Show `message` from every 403, 409, 422 and 429.
   b. On 403 for an order, or 409 "This order was cancelled.", remove the order from
      the local list and reload. On any other 409, keep the order, show the message and
      reload that order.
   c. On 401 "Your session has expired. Sign in again.", call /auth/refresh once; if
      that fails too, go to sign-in. On 401 "Your account can no longer use the app.
      Contact operations.", go to sign-in, show the message, and do not retry.
   d. Never sign in on app start. Keep the session and refresh it. Sign-in is limited to
      10 tries per email in 15 minutes (429), and successful sign-ins count too.
   e. If a refresh response is lost, retry with the SAME refresh token within 60
      seconds. An older refresh token signs the driver out everywhere.
   f. Signing in on a second phone signs the first phone out. The first phone then gets
      401 and must land on sign-in cleanly, without a loop.

3. PUSH (section 2.3)
   Register the FCM token with POST /driver/devices ({token, platform: android|ios})
   after sign-in and every time Firebase rotates it. On a data message
   {"type":"orders_changed"}, reload the order list. Keep the 45-second poll as the
   fallback. The app must be built against EZZY's Firebase project: the office gives you
   google-services.json and GoogleService-Info.plist. Tokens from any other Firebase
   project never receive anything.

4. SMALLER ADDITIONS (sections 2.4 to 2.9)
   - Send `lat` and `lng` with /proof and /fail when the phone has a fix.
   - Add a `reasonCode` picker on /fail, and keep the free-text `reason`: it is still
     required.
   - Show `Order.note` on the order screen.
   - Optional `photo` on /fail (multipart). Optional `signature` image on /proof.
   - Sign-in screen: label the field "Email or username". Add a "Forgot password?" link
     that opens https://ezzydelivery.qa/password/reset/request/ in the browser.

5. PROOF PHOTO CACHE (section 1e)
   `proofUrl` changes on every response and expires after 7 days. Cache proof photos by
   order id plus `updatedAt`, never by URL. On 404 "This photo link has expired.",
   reload the order.

Do NOT build anything in section 4: the duty switch, cash hand-in, pickups from sellers,
partial delivery, exchanges and returns. They stay in the EZZY web app.

Done when:
- A cash-on-delivery job can be delivered paid in cash, by POS with a reference, by
  Fawran with a reference, split between cash and Fawran, and as a part payment.
- A return job with a refund can be delivered only after the refund is confirmed.
- Every message in sections 1d and 5 reaches the driver word for word, and the app
  reacts as above (stay, reload, or drop the order).
- After an office assignment, the job shows on the phone within seconds when push
  works, and within 45 seconds when it does not.
- Signing in on a second phone sends the first phone to sign-in, with no loop.
````
