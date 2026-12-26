# COD split-payment settlement — design

- **Date:** 2026-12-25
- **Repos:** `EzzyDriverApp` (Flutter) + `ezzydelivery` (Django backend, sibling folder)
- **Branch (app):** `feature/in-app-update`
- **Status:** awaiting user review

## 1. Problem & intent

A single order's COD is sometimes paid **part cash + part card/Fawran/link**. The
driver needs to:

1. Hand in only the **cash** part (the rest already went to Ezzy's account).
2. **See and verify** the electronic parts (Fawran, payment link, card/POS) at
   submit time.
3. Get **one combined settlement statement** covering both — cash handed in and
   electronic already settled — rather than the electronic money being invisible.

Reported as: *"sometimes submit full amount in cash + card"* and *"fawran and link
and card payments should be listed to verify while cod submit … show in the list of
cod settlement to make all in one report statement."*

## 2. What already exists (verified in code)

The money **movement** is already correct — this is mainly a **visibility /
reporting** gap, plus one new payment method.

- **Money model = "cash leg only" (Option A, user-approved).**
  `WalletService.ELECTRONIC_METHODS = ['pos','fawran','bank','atm']`; electronic
  collections land in Ezzy's account at the door and are never "in hand".
  `task_cash_leg()` / `split_cash_leg()` return only the cash portion of a mixed
  split. `live_cod_in_hand()` already counts cash legs only.
- **Submit already deposits the cash leg only.** `submit_cod_to_admin(..., delivery_ids=…)`
  (both single `driver_cod_submit` and bulk `driver_cod_submit_bulk`) derives the
  deposit from `task_cash_leg(task)` per settled task and **ignores** the `amount`
  the view passes in. A `{cash:300, pos:200}` order already deposits **300**.
- **The app already shows cash-only amounts.** `HybridApiService.getPendingCod()`
  fetches full amounts from `ezzy_api driver/cod/pending/`, then applies
  `pending.cashOnly(handin)` using the per-task cash map from
  `driver_api driver/cash` (`handin_by_task` → `handin_cash_by_task`). Test
  `driver_api/tests_work.py::test_handin_counts_only_the_cash_part_of_each_job`
  confirms it returns cash-only legs.

### The real gaps

1. **Electronic legs are invisible at settle.** `cashOnly()` *drops* any order with
   no cash leg and replaces split amounts with the cash leg — so Fawran/card/link
   money never appears on the Settle screen and isn't in any slip/report. The
   driver can't verify it.
2. **No "link" method.** `PAYMENT_METHOD_CHOICES` = cash/pos/fawran/bank/atm. No
   payment-link option anywhere (model, door split, electronic list).
3. **Submit responses overstate split orders.** `driver_cod_submit` returns
   `cod_amount = task.cod_collected_amount` (full 500) and bulk returns
   `submitted_amount = Σ cod_collected_amount` (full) — not the cash actually
   deposited. The post-submit snackbar can therefore lie.
4. **No settle-time split entry.** The driver can split at the door
   (mark-delivered dialog: cash/pos/fawran), but cannot record/correct a split on
   the Settle COD screen (user asked for "both places").
5. **If `driver/cash` is unreachable**, `getPendingCod()` silently falls back to
   full amounts (the `catch` returns unmodified `pending`) — a likely cause of the
   "full amount" the user saw.

## 3. Goals / non-goals

**Goals**
- Add a new electronic method **`link` ("Payment link")** end-to-end.
- On the **Settle COD** screen: show, per selected order and in total, (a) **cash to
  hand in** (the Submit amount) and (b) **electronic already paid** — Fawran / card /
  link / bank / ATM — listed read-only **for verification**, never added to the cash
  total.
- After submit, show a **settlement slip** (combined statement): cash handed in,
  electronic verified, per-method totals, transaction code, date/time, order count.
  **Shareable** — exportable as PDF / via the share sheet.
- Allow a **settle-time split** on **single-order** submit (cash + electronic),
  reusing the existing door-split machinery.
- Make submit **responses truthful** (return the deposited cash + the electronic
  legs settled).
- Carry the electronic legs onto the **office/COD settlement record** so the office
  statement shows the full picture (app transaction detail + office ledger, §5d).
- **Mark electronic legs verified at submit:** confirming a hand-in also marks the
  electronic legs of included **0-cash (fully-electronic) orders** as
  verified/settled so they drop off the pending list (see §5e).

### Temporary app method gating (user decision, 2026-12-25 — "until we confirm soon")
In the **app only**, and **temporarily**, do **not** offer these as selectable
payment/settle methods: **Card/POS (`pos`)**, **Payment link (`link`)**, **ATM
deposit (`atm`)**. The app offers only **Cash, Fawran, Bank transfer** for now.
- Implement behind a single constant (e.g. `kEnabledSettleMethods` /
  `kEnabledSplitMethods`) so the three are re-enabled by flipping one flag when the
  user confirms — no logic rewrite.
- The backend still **adds** `link` and keeps `pos`/`atm`; gating is UI-side only.
  Existing data with `pos`/etc. legs still **displays** for verification — we gate
  *selection/entry*, not *display*.
- This is a temporary gate, not a permanent removal.

**Non-goals (YAGNI)**
- Per-order split editing inside a **bulk** submit (bulk keeps using each order's
  stored door split automatically — already correct).
- Reworking the office reconciliation UI beyond surfacing the electronic legs that
  the settlement already covers.
- Changing how fully-electronic orders get marked settled (see Open questions).

## 4. New payment method: `link` ("Payment link")

An online card/Fawran link sent to the customer; settles to Ezzy's account like
other electronic methods.

**Backend**
- `fleet.models.DriverTransaction.PAYMENT_METHOD_CHOICES` += `('link','Payment link')`.
  (`BusinessInvoicePayment.PAYMENT_METHOD_CHOICES` inherits it.) Generate the
  Django migration (choices-only; no schema change, but migration state must match).
- `WalletService.ELECTRONIC_METHODS` += `'link'`.
- `WalletService.LEG_ORDER` += `'link'` (after `fawran`, before `pos`? — order only
  affects fee-absorption ordering and display; proposed `('cash','fawran','link','pos','bank','atm')`).
- Door-split parsing in `ezzy_api/views.py` (~line 1475):
  `for m in ('cash','pos','fawran','link')`.
- `payment_method_display` maps in `submit_cod_to_admin` and elsewhere += `'link':'Payment link'`.

**Flutter**
- Mark-delivered dialog (`lib/widgets/dialogs.dart`): `Payment link` split field
  (`_splitLink`) and label exist in code, but door split + method picker render only
  `kEnabledSplitMethods` (so `pos`/`link`/`atm` are hidden until confirmed —
  temporary gate per §3). Flipping the flag re-enables them.
- Settle screen method labels include `link: 'Payment link'` (rendered only for
  enabled methods, or for legs already present on existing data, for display).

### 4b. Full ledger and books wiring (user decision after Task A1)

Task A1 showed that `WalletService.ELECTRONIC_METHODS` is not the only classifier:
several others fall through to **cash** for an unknown method. The user chose to
wire `link` fully now rather than defer it.

- **Ledger:** new `DriverTransaction.cod_link_after` column (a real schema
  migration, so §9's "choices-only" no longer holds). Link is swept to 0 by a
  deposit like Fawran/POS and never adds to running cash.
- **Books:** `books/accounts.py` keeps its own electronic list; `link` joins it.
- **Everything else:** `DeliveryTask` choices, the driver API, office views,
  templates and exports recognise and label it.
- **Invariant:** for link collections, ledger cash must equal `live_cod_in_hand`.
- The in-app gate (§3) is unchanged: drivers still cannot pick `link`.

## 5. API contract changes (Django)

### 5a. `GET driver/cod/pending/` (ezzy_api) — enrich each task
Add per-task, without removing existing fields:
```jsonc
{
  "task_id": 123,
  "cod_collected_amount": "500.00",   // unchanged (full collected)
  "cash_amount": "300.00",            // NEW: task_cash_leg − own refunds (the hand-in)
  "legs": [                            // NEW: non-cash legs for verification
    {"method": "pos", "amount": "200.00", "reference": "TERMID-0099"}
  ],
  "payment_method": "pos"             // NEW: dominant method (for a badge)
}
```
Also add top-level totals: `total_cash_to_handin`, and `electronic_totals`
(`{fawran, card, link, bank, atm}`) for the selected period, so the app need not
recompute. Keep `total_pending_cod` (= cash in hand) as-is.

> Decision: enrich `driver/cod/pending/` (the list the Settle screen already renders)
> rather than `driver/cash`, so one call drives the screen. The `driver/cash` handin
> merge stays as a correctness fallback.

### 5b. `POST driver/cod/submit/` (single) — accept optional split, truthful response
- Accept optional `payment_split` (`{cash, pos, fawran, link}` strings). When
  present and the task is not yet settled: validate each ≥ 0 and
  `Σ == cod_collected_amount (+ fee if applicable)`; write `task.payment_split` and
  re-derive `task.payment_method` (dominant) **inside the existing lock**, before
  settling. This reuses door-split semantics exactly.
- Keep `payment_method` for the single-method case (back-compat).
- Response: add `cash_submitted` (the real deposit = `task_cash_leg`), `legs`
  (electronic breakdown), keep `cod_amount` but document it as the full collected.

### 5c. `POST driver/cod/submit-bulk/` — truthful response only
- No split input (non-goal). Add `cash_submitted` (= actual deposit, the sum of cash
  legs) and `electronic_totals` to the response. `submitted_amount` stays for
  back-compat but the app shows `cash_submitted`.

### 5e. Verify-at-submit for 0-cash (fully-electronic) orders (user decision)
Today a 0-cash order (`task_cash_leg == 0`) is skipped by `submit_cod_to_admin`
(`if task_cash_leg <= 0: continue`) and never gets `cod_settled`, so it lingers on
pending forever. New behavior: when the driver confirms a hand-in, the electronic
legs of the included 0-cash orders are **marked verified/settled** and drop off
pending.
- Mechanism: pass these task ids explicitly (e.g. `verify_ids` alongside
  `delivery_ids`) to a backend path that marks them `cod_settled=True`
  (+ `cod_settled_at`) **without** moving cash (no `cod_deposit` amount for them) —
  they are recorded as verified electronic, not a cash deposit. Keep it inside the
  same lock/atomic block.
- The `cod_deposit` description / linked `delivery_ids` records both the cash orders
  and the verified-electronic orders so the statement is complete.
- **Risk:** this changes settle state for orders that never moved cash. Must not
  create or destroy any cash liability (`live_cod_in_hand` unchanged for these,
  since their cash leg is already 0). Needs dedicated tests (idempotency,
  concurrent submit, and that `live_cod_in_hand` is untouched).

### 5d. Combined statement — BOTH app and office (user decision)
The `DriverTransaction` `cod_deposit` already links `delivery_ids`; enumerate each
settled task's electronic legs (from `task.payment_split` / `payment_method` +
`cod_reference`) and show the combined statement in **both** places:

- **Driver app:** the COD deposit's **transaction detail**
  (`lib/screens/transaction_detail_screen.dart`) and the post-submit **settlement
  slip** (§6) show cash handed in + electronic-by-method for the orders in that
  hand-in.
- **Office page:** `workforce/views.py::cod_ledger` (line ~19124) and
  `cod_settlement_report` (line ~18534) + their templates
  (`workforce/templates/workforce/cod_ledger.html`) gain an electronic-legs
  breakdown column/section per hand-in, so the office statement shows cash +
  Fawran/card/link/bank/ATM as one report. Driver-detail `cod_ledger_rows`
  (line ~11088) shown on `driver_detail.html` likewise.

## 6. Flutter app changes

- **Models** (`lib/models/cod_pending.dart`): add `cashAmount`, `legs`
  (`List<CodLeg{method, amount, reference}>`), `paymentMethod` to `CodPendingTask`;
  add `electronicTotals` + `totalCashToHandin` to `CodPending`. Keep `cashOnly()` as
  fallback but prefer the server `cash_amount` when present.
- **`lib/models/cod_submit_result.dart`**: add `cashSubmitted` + `legs`.
- **Settle screen** (`lib/screens/cod_reconcile_screen.dart`):
  - Per-order row: cash to hand in + a small breakdown chip row for electronic legs.
  - A read-only **"Already paid electronically — verify"** card listing Fawran /
    Card / Link / Bank / ATM totals for the selection (not added to the Submit
    amount).
  - Submit button amount = Σ cash legs (already the case; now backed by
    `cash_amount`).
  - Method chips / **split editor**: offer only the **enabled** methods
    (`kEnabledSettleMethods = {cash, fawran, bank}` for now; `pos`/`link`/`atm`
    gated off per §3). The split editor (single selected order) enters only enabled
    methods, validated to sum to the collected amount; sends `payment_split`.
  - After submit: a **settlement slip** screen (cash handed in, electronic verified
    per method, txn code, date/time, order count) with a **Share/Export PDF** action
    (`printing`/`pdf` + `share_plus`, or platform share of a rendered image).
- **Providers** (`lib/state/cod_reconcile_provider.dart`): carry `paymentSplit` for
  single submit; expose electronic totals; keep `submittedAmount` = cash submitted.
- **Services**: `api_service.dart` (interface), `ezzy_api_service.dart`,
  `rest_api_service.dart`, `mock_api_service.dart`, `hybrid_api_service.dart` —
  send `payment_split`, parse new fields. `mock_api_service` returns representative
  split data so the screen is testable offline.
- **Offline** (`lib/services/offline_queue.dart`): persist `payment_split` for a
  queued single submit.

## 7. Test cases

**Backend (pytest/Django)**
- `driver/cod/pending/` returns `cash_amount` = cash leg and `legs` for a
  `{cash:300, pos:200}` order; `cash_amount == cod_collected_amount` for plain cash.
- Single submit with `payment_split` writes `task.payment_split`, deposits the cash
  leg, response `cash_submitted` == cash leg; rejects a split that doesn't sum to the
  collected amount; rejects a split on an already-settled task.
- Bulk submit response `cash_submitted` == Σ cash legs (not Σ full).
- `link` counts as electronic: a `{cash:0, link:500}` order → 0 cash in hand, not
  listed for hand-in, listed under electronic.
- **Verify-at-submit (§5e):** confirming a hand-in that includes a 0-cash order marks
  it `cod_settled` with **no cash movement**; `live_cod_in_hand` unchanged; repeat
  confirm is a no-op; concurrent submit safe.
- Existing `test_handin_counts_only_the_cash_part_of_each_job` still passes.

**Flutter (widget/unit)**
- `CodPendingTask.fromJson` parses `cash_amount`/`legs`.
- Settle screen: Submit amount = Σ cash legs; electronic card shows legs and is not
  added to the total; split editor validates sum; slip renders after submit.
- **Method gating:** only `cash/fawran/bank` chips render; `pos/link/atm` hidden.
  Flipping `kEnabledSettleMethods` reveals them (guard test both states).
- **Slip share:** PDF/share action produces a file without crashing (smoke test).
- Mock service drives a split order end-to-end.

## 8. Affected files

**Django (`ezzydelivery`)**
- `fleet/models.py` (choices) + new migration
- `fleet/wallet_service.py` (`ELECTRONIC_METHODS`, `LEG_ORDER`, display maps)
- `ezzy_api/views.py` (`driver_cod_pending`, `driver_cod_submit`,
  `driver_cod_submit_bulk`, door-split parse)
- `driver_api/views_work.py` (optional: electronic legs on cash summary)
- `workforce/views.py` (`cod_ledger` ~19124, `cod_settlement_report` ~18534,
  driver-detail `cod_ledger_rows` ~11088) + `workforce/templates/workforce/cod_ledger.html`,
  `driver_detail.html` (office combined statement)
- `lib/screens/transaction_detail_screen.dart` (app side of the combined statement)
- tests under `driver_api/` / `ezzy_api/` / `workforce/`

**Flutter (`EzzyDriverApp`)**
- `lib/models/cod_pending.dart`, `lib/models/cod_submit_result.dart`
- `lib/screens/cod_reconcile_screen.dart` (+ new slip widget)
- `lib/state/cod_reconcile_provider.dart`
- `lib/services/{api_service,ezzy_api_service,rest_api_service,mock_api_service,hybrid_api_service}.dart`
- `lib/services/offline_queue.dart`
- `lib/widgets/dialogs.dart` (link split field, gated)
- new `lib/screens/cod_slip_screen.dart` (or widget) + PDF/share deps in
  `pubspec.yaml` (`pdf`/`printing` + `share_plus`)
- a gating constant file (e.g. `lib/config/settle_methods.dart`)
- `docs/CHANGELOG.md`

## 9. Risks & rollout

- **Back-compat:** all new request fields optional; new response fields additive.
  App must tolerate their absence (older backend) — degrade to current behavior.
- **Migration:** choices-only, safe; still ship the migration file.
- **Money correctness:** we do **not** change the deposit math; we expose and label
  it. The split-at-settle path writes `payment_split` only inside the existing lock
  and validates the sum, so it cannot create phantom cash in hand.
- **Verify-at-submit (§5e):** the one behavior change. Guard it so it only flips
  `cod_settled` on 0-cash orders and never moves cash; cover with idempotency and
  concurrency tests, and confirm `live_cod_in_hand` is unaffected.
- **Temporary gate:** `pos`/`link`/`atm` are UI-gated, not removed; one flag flip
  re-enables. Fawran remains the only enabled electronic method meanwhile.
- **Deploy order:** backend first (additive), then app.

## 10. Open questions for review

1. ~~Office statement UI~~ — **RESOLVED: both** app transaction detail + slip AND
   office `cod_ledger`/`cod_settlement_report` + driver detail. See §5d.
2. ~~Fully-electronic orders~~ — **RESOLVED: mark verified at submit.** See §5e.
3. ~~Settlement slip shareable?~~ — **RESOLVED: yes, PDF/share.** See §3 / §6.
4. **`LEG_ORDER` placement of `link`** — proposed
   `('cash','fawran','link','pos','bank','atm')` unless you prefer otherwise.

### Note on sequencing
The app **method gating** (§3) hides `pos`/`link`/`atm` from *new* selection now,
while §5e "verify at submit" and the electronic-legs verification UI must still
handle `pos`/`link`/`atm` legs that already exist on collected orders. The two are
consistent: we gate *entry of new* electronic splits in-app, but still *display and
verify* existing electronic legs. `fawran` stays fully enabled throughout.

## Addendum (2026-12-25): how electronic payments are verified

This replaces any earlier text on marking 0-cash orders verified.

- Fawran/link/card-only jobs are settled at the door, so they are not in the unsettled list.
- A hand-in already closes every electronic collection since the previous hand-in. The Settle COD screen lists those collections, and submitting confirms them.
- With no cash to hand in, the driver submits a 0.00 hand-in. It is refused while the driver still holds cash or has open door refunds.
- Finance's bank reconciliation stays a separate step.
