# COD Split-Payment Settlement Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let drivers settle COD orders paid partly in cash and partly electronically — handing in only the cash, verifying the electronic legs, and producing one combined settlement statement in the app and the office.

**Architecture:** The backend money model (deposit = cash leg only) is unchanged; we expose and label it. Backend changes are additive to the `ezzy_api` COD endpoints plus a new `link` method and a "verify electronic at submit" path; the Flutter app renders cash-to-hand-in vs electronic-to-verify, adds a shareable slip, and temporarily gates card/link/ATM out of *new* selection behind one flag.

**Tech Stack:** Django + DRF (`ezzydelivery`), Flutter + provider (`EzzyDriverApp`), `pdf`/`printing` + `share_plus` for the slip.

**Spec:** `docs/superpowers/specs/2026-12-25-cod-split-settlement-design.md` (read it alongside this plan).

## Global Constraints

- Two repos: backend `c:\00-web-dev\django-ezzydelivery\ezzydelivery`, app `c:\00-web-dev\django-ezzydelivery\EzzyDriverApp` (working dir, branch `feature/in-app-update`).
- **Money math unchanged** except §5e (verify-at-submit for 0-cash orders); never create/destroy cash liability. `live_cod_in_hand` is the single source of truth.
- All **new request fields optional**; all **new response fields additive**; the app must degrade to current behavior against an older backend.
- Money values are **display strings, 2 decimals**.
- Electronic methods: `ELECTRONIC_METHODS = ['pos','fawran','bank','atm','link']` after Task A1.
- `LEG_ORDER = ('cash','fawran','link','pos','bank','atm')`.
- App temporary gate: `kEnabledSettleMethods = ['cash','fawran','bank']`, `kEnabledSplitMethods = ['cash','fawran']`. Card/POS, Payment link, ATM are gated out of *new selection only*; existing legs still display.
- **Deploy order: backend first** (additive), then app.
- Commit messages end with `Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>`.

## Review Focus

- **`driver/cash` or new fields unreachable / absent (older backend):** app must still show a usable Settle screen with correct cash amounts — covered in Task B2 (parse-with-defaults) and Task B4 (fallback to `cashOnly(handin)`).
- **Split that does not sum to the collected amount:** backend rejects with 400 — covered in Task A3.
- **Duplicate / concurrent submit including `verify_ids`:** idempotent, no double settle, `live_cod_in_hand` unchanged — covered in Task A5.
- **Existing `pos`/`link`/`atm` legs while those methods are gated in-app:** must still render for verification (gate blocks entry, not display) — covered in Task B5 and Task B7.
- **A fully-electronic order selected alone (0 cash):** Submit must still work (verify-only, no cash) and the slip must read correctly — covered in Task A5 and Task B6.

---

## PHASE A — Backend (`ezzydelivery`)

### Task A1: Add `link` payment method and electronic classification

**Files:**
- Modify: `fleet/models.py` (`DriverTransaction.PAYMENT_METHOD_CHOICES`)
- Modify: `fleet/wallet_service.py` (`ELECTRONIC_METHODS`, `LEG_ORDER`, `payment_method_display` maps)
- Modify: `ezzy_api/views.py` (door-split parse loop ~line 1475)
- Create: migration `fleet/migrations/XXXX_add_link_payment_method.py`
- Test: `fleet/tests/test_wallet_link_method.py`

**Interfaces:**
- Produces: `'link'` recognised everywhere electronic methods are; `split_cash_leg`/`task_cash_leg` treat a `link` leg as non-cash.

- [ ] **Step 1: Write failing tests**
```python
def test_link_in_payment_method_choices():
    assert 'link' in dict(DriverTransaction.PAYMENT_METHOD_CHOICES)

def test_link_is_electronic():
    assert 'link' in WalletService.ELECTRONIC_METHODS

def test_task_cash_leg_excludes_link():
    # task collected 500 fully via link → 0 cash in hand
    task = make_task(cod_collected_amount='500.00', payment_method='link')
    assert WalletService.task_cash_leg(task) == Decimal('0')

def test_split_cash_leg_with_link():
    # {cash:300, link:200} → cash leg 300
    assert WalletService.split_cash_leg({'cash':'300','link':'200'}) == Decimal('300')
```
- [ ] **Step 2: Run tests, verify they fail** — Run: `python manage.py test fleet.tests.test_wallet_link_method -v2` → FAIL.
- [ ] **Step 3: Add `('link','Payment link')` to `DriverTransaction.PAYMENT_METHOD_CHOICES`; append `'link'` to `ELECTRONIC_METHODS`; set `LEG_ORDER = ('cash','fawran','link','pos','bank','atm')`; add `'link':'Payment link'` to the display maps in `submit_cod_to_admin`; extend the door-split parse loop in `ezzy_api/views.py` to `for m in ('cash','pos','fawran','link')`.**
- [ ] **Step 4: Create migration** — Run: `python manage.py makemigrations fleet` (choices-only; no schema change).
- [ ] **Step 5: Run tests, verify PASS** — Run: `python manage.py test fleet.tests.test_wallet_link_method -v2` → PASS.
- [ ] **Step 6: Commit** — `feat(cod): add 'link' (Payment link) electronic method`

---

### Task A1b: Carry `link` through the running COD ledger (user decision: "Fully wire link now")

**Files:**
- Modify: `fleet/models.py` (`cod_link_after`, `cod_after_total`) + new schema migration
- Modify: `fleet/wallet_service.py` (`recalculate_cod_balances`, `ledger_cod_balances`, `_collection_method_counts`, `collection_row_legs`, `deposit_method_breakdown`)
- Test: `fleet/tests_wallet_link_ledger.py`

**Interfaces:**
- Produces: `DriverTransaction.cod_link_after` (Decimal, default 0); `link` and `link_orders` keys on `ledger_cod_balances()` and `deposit_method_breakdown()`; a `link` key from `collection_row_legs()`.

- [ ] **Step 1: Write failing tests** — link-only 500 collection: `cod_link_after == 500`, `cod_cash_after == 0`, ledger cash equals `live_cod_in_hand`; `{cash:300, link:200}`: cash 300, link 200, total 500; a deposit sweeps link to 0 and takes only 300 cash; `deposit_method_breakdown` reports `link == 200`, `link_orders == 1`, total 500; second `recalculate_cod_balances` returns 0; a fee paid by link never enters cash; a ledger with no link rows is unchanged.
- [ ] **Step 2: Run tests, verify fail.**
- [ ] **Step 3: Add the column and migration; handle link at every place the five functions name fawran/pos.**
- [ ] **Step 4: Run the new tests and every existing fleet/driver_api/workforce COD test module, verify PASS.**
- [ ] **Step 5: Commit** — `feat(cod): carry payment link through the running COD ledger`

---

### Task A1c: Recognise `link` in every other method list

**Files:**
- Modify: `books/accounts.py`, `delivery/models.py` (+ choices migration), `driver_api/payments.py`, `driver_api/report.py`, `driver_api/views_work.py`, `fleet/views.py`, `workforce/views.py`, and the templates/JS that label or total collection methods
- Test: `books`/`driver_api`/`workforce` test modules, per repo layout

**Interfaces:**
- Produces: `link` classified as electronic in books; accepted by the driver API; labelled `Payment link` on screen; shown in office and PWA totals; `link` row on `GET driver/cash`.

- [ ] **Step 1: Audit every `'fawran'` occurrence in non-migration code; record each as "change" or "leave, because".** Payout/salary/expense method lists (money Ezzy pays out) are left alone.
- [ ] **Step 2: Write failing tests** — books sends a link collection to electronic clearing, not cash with drivers; `payments.py` accepts `link` single and split; `GET driver/cash` totals include link; office ledger/report totals include link.
- [ ] **Step 3: Implement. Driver-facing pickers must not offer `link` yet (the temporary gate).**
- [ ] **Step 4: Run tests, verify PASS.**
- [ ] **Step 5: Commit** — `feat(cod): recognise payment link across books, driver API and office`

---

### Task A2: Electronic-legs helper + enrich `GET driver/cod/pending/`

**Files:**
- Modify: `fleet/wallet_service.py` (add `electronic_legs`)
- Modify: `ezzy_api/views.py` (`driver_cod_pending`, ~line 4985)
- Test: `ezzy_api/tests/test_cod_pending_legs.py`

**Interfaces:**
- Produces: `WalletService.electronic_legs(task) -> list[dict]` where each dict is `{'method': str, 'amount': str(2dp), 'reference': str}` for the non-cash portion(s) of a collection.
- Produces (response): each task gains `cash_amount` (str 2dp), `legs` (list as above), `payment_method` (str); top level gains `total_cash_to_handin` (str) and `electronic_totals` (`{fawran,card,link,bank,atm}` str map). Existing fields unchanged.

- [ ] **Step 1: Write failing tests**
```python
def test_pending_task_reports_cash_leg_and_legs_for_split():
    # order {cash:300, pos:200}
    r = get('/api/v1/driver/cod/pending/')
    t = r.json()['tasks'][0]
    assert t['cash_amount'] == '300.00'
    assert {'method':'pos','amount':'200.00'} <= t['legs'][0].items()  # reference may be ''

def test_pending_cash_amount_equals_full_for_plain_cash():
    t = get_first_task(cod='500.00', method='cash')
    assert t['cash_amount'] == '500.00' and t['legs'] == []

def test_pending_electronic_totals_present():
    assert 'electronic_totals' in get('/api/v1/driver/cod/pending/').json()
```
- [ ] **Step 2: Run tests, verify fail.**
- [ ] **Step 3: Implement `electronic_legs(task)` in `fleet/wallet_service.py`.** Derive from `payment_split` (entries whose method ∈ `ELECTRONIC_METHODS`, amount > 0) or, when no split and `payment_method ∈ ELECTRONIC_METHODS`, a single leg for `cod_collected_amount`; `reference = task.cod_reference or ''`. Order by `LEG_ORDER`.
- [ ] **Step 4: In `driver_cod_pending`, add `cash_amount` (= `handin_cash_by_task` for the task, or `task_cash_leg`), `legs`, `payment_method` per task; add `total_cash_to_handin` and `electronic_totals` at top level.**
- [ ] **Step 5: Run tests, verify PASS.**
- [ ] **Step 6: Commit** — `feat(cod): expose cash leg + electronic legs on pending COD`

---

### Task A3: Single submit — accept optional `payment_split`, truthful response

**Files:**
- Modify: `ezzy_api/views.py` (`driver_cod_submit`, ~line 4911)
- Test: `ezzy_api/tests/test_cod_submit_split.py`

**Interfaces:**
- Consumes: `electronic_legs` (A2), `'link'` method (A1).
- Produces (request): optional `payment_split` (`{method: str amount}`). Produces (response): adds `cash_submitted` (str 2dp, the actual deposit) and `legs` (list from A2). Existing keys kept; `cod_amount` documented as the full collected.

- [ ] **Step 1: Write failing tests**
```python
def test_submit_with_split_writes_split_and_deposits_cash_leg():
    r = post('/api/v1/driver/cod/submit/', {'task_id':id, 'payment_split':{'cash':'300','pos':'200'}})
    assert r.status_code == 200
    assert r.json()['cash_submitted'] == '300.00'
    task.refresh_from_db(); assert task.payment_split == {'cash':300.0,'pos':200.0}

def test_submit_split_not_summing_to_collected_is_rejected():
    r = post(..., {'task_id':id, 'payment_split':{'cash':'100','pos':'200'}})  # collected 500
    assert r.status_code == 400

def test_submit_split_on_settled_task_rejected():
    assert post_after_settle(...).status_code == 400
```
- [ ] **Step 2: Run tests, verify fail.**
- [ ] **Step 3: In `driver_cod_submit`, parse optional `payment_split`; validate each ≥ 0 and `Σ == task.cod_collected_amount` (+ fee if the task carries one), inside the existing `transaction.atomic()` + `select_for_update` block and before settling; write `task.payment_split` and set `task.payment_method = max(split, key=split.get)`; then proceed through `submit_cod_to_admin` unchanged. Add `cash_submitted` (= `WalletService.task_cash_leg(task)` as settled) and `legs` to the response.**
- [ ] **Step 4: Run tests, verify PASS.**
- [ ] **Step 5: Commit** — `feat(cod): single COD submit accepts split, returns cash + legs`

---

### Task A4: Bulk submit — truthful response

**Files:**
- Modify: `ezzy_api/views.py` (`driver_cod_submit_bulk`, ~line 5520)
- Test: `ezzy_api/tests/test_cod_submit_bulk_cash.py`

**Interfaces:**
- Produces (response): adds `cash_submitted` (str 2dp, = Σ cash legs actually deposited) and `electronic_totals`. `submitted_amount` kept for back-compat.

- [ ] **Step 1: Write failing test**
```python
def test_bulk_submit_cash_submitted_is_sum_of_cash_legs():
    # two orders: {cash:300,pos:200} and {cash:500}
    r = post('/api/v1/driver/cod/submit-bulk/', {'task_ids':[a,b], 'payment_method':'cash'})
    assert r.json()['cash_submitted'] == '800.00'
    assert r.json()['submitted_amount'] == '1000.00'  # unchanged full sum
```
- [ ] **Step 2: Run test, verify fail.**
- [ ] **Step 3: Compute the deposited cash from the settled tasks (sum of `task_cash_leg`) and add `cash_submitted` + `electronic_totals` to the response; do not change settle logic.**
- [ ] **Step 4: Run test, verify PASS.**
- [ ] **Step 5: Commit** — `feat(cod): bulk COD submit returns cash_submitted + electronic totals`

---

### Task A5: Verify-at-submit for 0-cash (fully-electronic) orders

**Files:**
- Modify: `fleet/wallet_service.py` (add `mark_electronic_verified`)
- Modify: `ezzy_api/views.py` (`driver_cod_submit` and `driver_cod_submit_bulk` accept `verify_ids`)
- Test: `ezzy_api/tests/test_cod_verify_electronic.py`

**Interfaces:**
- Produces: `WalletService.mark_electronic_verified(driver, task_ids, created_by=None) -> list[int]` — inside one atomic/locked block, marks each given task `cod_settled=True`, `cod_settled_at=now` **only if** `task_cash_leg(task) <= 0` and not already settled; moves no cash; returns the ids it closed. Idempotent.
- Produces (request): optional `verify_ids` list on both submit endpoints. Produces (response): `verified_ids` list.

- [ ] **Step 1: Write failing tests**
```python
def test_verify_marks_zero_cash_order_settled_without_cash_move():
    before = WalletService.live_cod_in_hand(driver)
    r = post('/api/v1/driver/cod/submit/', {'task_id':cash_id, 'verify_ids':[elec_id]})
    assert r.status_code == 200 and elec_id in r.json()['verified_ids']
    elec.refresh_from_db(); assert elec.cod_settled is True
    assert WalletService.live_cod_in_hand(driver) == before - Decimal('cash_leg_of_cash_id')

def test_verify_is_idempotent():
    post(..., {'verify_ids':[elec_id]}); r2 = post(..., {'verify_ids':[elec_id]})
    assert elec_id not in r2.json()['verified_ids']  # already closed

def test_verify_refuses_order_with_cash_leg():
    r = post(..., {'verify_ids':[split_id]})  # has cash leg
    assert split_id not in r.json()['verified_ids']
```
- [ ] **Step 2: Run tests, verify fail.**
- [ ] **Step 3: Implement `mark_electronic_verified` in `fleet/wallet_service.py` (lock the driver + tasks, guard `task_cash_leg<=0` and `not cod_settled`, set settled fields, no `record_transaction` for cash). Call it from both submit views with the request's `verify_ids`, inside their existing atomic blocks; add `verified_ids` to both responses.**
- [ ] **Step 4: Run tests, verify PASS; also run `fleet` + `driver_api` COD suites to confirm `live_cod_in_hand` unaffected.**
- [ ] **Step 5: Commit** — `feat(cod): mark 0-cash electronic orders verified at submit`

---

### Task A6: Office combined statement (cod_ledger / settlement report / driver detail)

**Files:**
- Modify: `workforce/views.py` (`cod_ledger` ~19124, `cod_settlement_report` ~18534, driver-detail `cod_ledger_rows` ~11088)
- Modify: `workforce/templates/workforce/cod_ledger.html`, `driver_detail.html`
- Test: `workforce/tests/test_cod_ledger_legs.py`

**Interfaces:**
- Consumes: `electronic_legs` (A2); a `cod_deposit` txn's linked `delivery_ids`.
- Produces: each ledger/report row for a `cod_deposit` carries an `electronic_legs` breakdown (per method totals across the hand-in's orders) in the view context and rendered in the template.

- [ ] **Step 1: Write failing test**
```python
def test_cod_ledger_row_carries_electronic_legs():
    # a cod_deposit covering a {cash:300,pos:200} order
    ctx = render_cod_ledger_context(driver)
    row = ctx['cod_ledger_rows'][0]
    assert row.electronic_legs['pos'] == Decimal('200.00')
```
- [ ] **Step 2: Run test, verify fail.**
- [ ] **Step 3: In the three view sites, annotate each `cod_deposit` row with per-method electronic totals aggregated from its `delivery_ids`' tasks via `electronic_legs`; render a breakdown section/column in the two templates.**
- [ ] **Step 4: Run test, verify PASS.**
- [ ] **Step 5: Commit** — `feat(cod): show electronic legs on office COD ledger & report`

---

## PHASE B — Flutter app (`EzzyDriverApp`)

### Task B1: Method gating config

**Files:**
- Create: `lib/config/settle_methods.dart`
- Test: `test/config/settle_methods_test.dart`

**Interfaces:**
- Produces: `const kEnabledSettleMethods = <String>['cash','fawran','bank'];`, `const kEnabledSplitMethods = <String>['cash','fawran'];`, `const kMethodNames = <String,String>{'cash':'Cash','pos':'Card / POS','fawran':'Fawran','link':'Payment link','bank':'Bank transfer','atm':'ATM deposit'};`

- [ ] **Step 1: Write failing test** — asserts `kEnabledSettleMethods` excludes `pos/link/atm`, includes `cash/fawran/bank`; `kMethodNames['link'] == 'Payment link'`.
- [ ] **Step 2: Run `flutter test test/config/settle_methods_test.dart`, verify fail.**
- [ ] **Step 3: Create the file with the three consts above.**
- [ ] **Step 4: Run test, verify PASS.**
- [ ] **Step 5: Commit** — `feat(cod): add temporary settle-method gating config`

---

### Task B2: Models — legs, cash amount, totals, submit result

**Files:**
- Modify: `lib/models/cod_pending.dart`
- Modify: `lib/models/cod_submit_result.dart`
- Test: `test/models/cod_pending_test.dart`, `test/models/cod_submit_result_test.dart`

**Interfaces:**
- Produces: `class CodLeg { final String method, amount, reference; factory CodLeg.fromJson(...); }`
- Produces: `CodPendingTask` gains `String? cashAmount; List<CodLeg> legs; String? paymentMethod;` (all parsed with safe defaults when absent).
- Produces: `CodPending` gains `String? totalCashToHandin; Map<String,String> electronicTotals;`
- Produces: `CodSubmitResult` gains `String cashSubmitted; List<CodLeg> legs;` (default `'0'`/`const []`).

- [ ] **Step 1: Write failing tests** — `fromJson` parses `cash_amount`, `legs`, `payment_method`, `electronic_totals`, `cash_submitted`; and tolerates their absence (older backend) returning defaults.
- [ ] **Step 2: Run tests, verify fail.**
- [ ] **Step 3: Add `CodLeg` and the new fields/parsers. `CodPendingTask.cashAmount` falls back to `codCollectedAmount` when null; keep `withAmount` and `cashOnly`.**
- [ ] **Step 4: Run tests, verify PASS.**
- [ ] **Step 5: Commit** — `feat(cod): model cash leg, electronic legs and totals`

---

### Task B3: API services — send split/verify, parse new fields

**Files:**
- Modify: `lib/services/api_service.dart` (interface)
- Modify: `lib/services/ezzy_api_service.dart`, `rest_api_service.dart`, `hybrid_api_service.dart`, `mock_api_service.dart`
- Test: `test/services/mock_api_cod_split_test.dart`

**Interfaces:**
- Produces: `Future<CodSubmitResult> submitCod(int taskId, {String paymentMethod='cash', Map<String,String>? paymentSplit, List<int>? verifyIds, String? notes});` and `submitCodBulk(List<int> taskIds, {String paymentMethod='cash', List<int>? verifyIds, String? notes});` across all implementations.

- [ ] **Step 1: Write failing test** — mock service: a pending split order exposes `cashAmount` and `legs`; `submitCod` with `paymentSplit` returns `cashSubmitted` = cash leg; `mock` lists a fully-electronic order with 0 cash.
- [ ] **Step 2: Run test, verify fail.**
- [ ] **Step 3: Extend the interface and all implementations; `ezzy_api_service`/`rest_api_service` put `payment_split`/`verify_ids` in the POST body when non-null and parse the new response fields; `mock_api_service` returns representative split + electronic-only data.**
- [ ] **Step 4: Run test, verify PASS; run `flutter analyze`.**
- [ ] **Step 5: Commit** — `feat(cod): api services carry split/verify and parse legs`

---

### Task B4: Provider — split, verify ids, electronic totals

**Files:**
- Modify: `lib/state/cod_reconcile_provider.dart`
- Test: `test/state/cod_reconcile_provider_test.dart`

**Interfaces:**
- Consumes: services (B3), models (B2).
- Produces: `submitSelected({String paymentMethod='cash', Map<String,String>? paymentSplit, String? notes})`; getters `Map<String,String> get selectedElectronicTotals`, `String get selectedCashToHandin` (Σ `cashAmount`); internally computes `verifyIds` = selected tasks whose `cashAmount` is `0`.

- [ ] **Step 1: Write failing tests** — with a mock api: `selectedCashToHandin` = Σ cash legs (not full); `selectedElectronicTotals` aggregates legs; selecting a 0-cash order routes it into `verifyIds` on submit; `submittedAmount` after submit = cash submitted.
- [ ] **Step 2: Run tests, verify fail.**
- [ ] **Step 3: Implement the getters and the `verifyIds` computation; pass `paymentSplit`/`verifyIds` to the api; set `submittedAmount` from `lastResult.cashSubmitted`.**
- [ ] **Step 4: Run tests, verify PASS.**
- [ ] **Step 5: Commit** — `feat(cod): provider tracks cash, electronic totals and verify ids`

---

### Task B5: Settle COD screen — cash vs electronic, gated methods, split editor

**Files:**
- Modify: `lib/screens/cod_reconcile_screen.dart`
- Test: `test/screens/cod_reconcile_screen_test.dart`

**Interfaces:**
- Consumes: provider (B4), config (B1), models (B2).

- [ ] **Step 1: Write failing widget tests** — Submit button label uses `selectedCashToHandin`; an "Already paid electronically — verify" card lists legs and is NOT added to the submit amount; method chips render only `kEnabledSettleMethods`; a per-order row with existing `pos` leg still shows that leg (display not gated); the split editor (single order) rejects a split that doesn't sum to the collected amount.
- [ ] **Step 2: Run tests, verify fail.**
- [ ] **Step 3: Replace the method source with `kEnabledSettleMethods`/`kMethodNames`; read amounts from `cashAmount`; add the electronic-verify card from `selectedElectronicTotals`; add a split-editor bottom sheet for a single selected order that enters `kEnabledSplitMethods` and calls `submitSelected(paymentSplit: …)`.**
- [ ] **Step 4: Run tests, verify PASS.**
- [ ] **Step 5: Commit** — `feat(cod): settle screen shows cash + electronic, gated methods, split editor`

---

### Task B6: Settlement slip screen + PDF/share

**Files:**
- Create: `lib/screens/cod_slip_screen.dart`
- Modify: `pubspec.yaml` (`pdf`, `printing`, `share_plus`)
- Modify: `lib/screens/cod_reconcile_screen.dart` (navigate to slip after submit)
- Test: `test/screens/cod_slip_screen_test.dart`

**Interfaces:**
- Consumes: `CodSubmitResult` (cashSubmitted, legs, transactionCode, submittedAt, tasksSettled).
- Produces: `CodSlipScreen({required CodSubmitResult result, required String cashHandedIn, required Map<String,String> electronicTotals})` with a Share/Export-PDF action.

- [ ] **Step 1: Write failing widget test** — slip renders cash handed in, each electronic method total, txn code and date; a Share button exists; building the PDF document returns non-empty bytes (smoke).
- [ ] **Step 2: Run test, verify fail.**
- [ ] **Step 3: Add deps (`flutter pub get`); build the slip widget + a `pw.Document` builder; wire a share action via `printing`/`share_plus`; push the slip after a successful submit.**
- [ ] **Step 4: Run test, verify PASS; `flutter analyze`.**
- [ ] **Step 5: Commit** — `feat(cod): shareable settlement slip (PDF/share)`

---

### Task B7: Mark-delivered dialog — gated link field

**Files:**
- Modify: `lib/widgets/dialogs.dart`
- Test: `test/widgets/deliver_dialog_split_test.dart`

**Interfaces:**
- Consumes: config (B1).

- [ ] **Step 1: Write failing widget tests** — when split is enabled, only `kEnabledSplitMethods` fields render (`Cash`, `Fawran`); `Card / POS`, `Payment link` fields are hidden; a `_splitLink` controller + `'link'` key exist in `_split` wiring so flipping the flag reveals it.
- [ ] **Step 2: Run tests, verify fail.**
- [ ] **Step 3: Add `_splitLink` controller + `add('link', _splitLink)` in `_split`; drive the split-field list and the single-method picker from `kEnabledSplitMethods`/`kEnabledSettleMethods` + `kMethodNames`.**
- [ ] **Step 4: Run tests, verify PASS.**
- [ ] **Step 5: Commit** — `feat(cod): deliver dialog supports link split, gated by flag`

---

### Task B8: Transaction detail — combined statement (app side)

**Files:**
- Modify: `lib/screens/transaction_detail_screen.dart`
- Modify: `lib/models/transaction.dart` (parse `legs` if present on a `cod_deposit`)
- Test: `test/screens/transaction_detail_legs_test.dart`

**Interfaces:**
- Consumes: `CodLeg` (B2).
- Produces: a COD-deposit transaction shows cash deposited + an electronic-legs breakdown when present.

- [ ] **Step 1: Write failing test** — a `cod_deposit` transaction with `legs` renders the per-method electronic breakdown; without `legs`, renders as today.
- [ ] **Step 2: Run test, verify fail.**
- [ ] **Step 3: Parse optional `legs` on `Transaction`; render a breakdown card on the detail screen when non-empty.**
- [ ] **Step 4: Run test, verify PASS.**
- [ ] **Step 5: Commit** — `feat(cod): transaction detail shows electronic legs`

> Depends on the backend including `legs` on the transactions payload. If that payload is out of scope for Phase A, add the field to the `driver_transactions` serializer in `ezzy_api/views.py` as part of this task and cover it with a backend test.

---

### Task B9: Offline queue — persist split for queued single submit

**Files:**
- Modify: `lib/services/offline_queue.dart`
- Test: `test/services/offline_queue_cod_test.dart`

**Interfaces:**
- Consumes: `submitCod(..., paymentSplit:)` (B3).

- [ ] **Step 1: Write failing test** — a queued `cod_submit` op round-trips `paymentSplit` (and `verifyIds`) through JSON and replays them into `submitCod`.
- [ ] **Step 2: Run test, verify fail.**
- [ ] **Step 3: Add a `cod_submit` queue op (or extend the existing one) that stores/reads `paymentSplit` via the existing `_splitFrom` helper and `verifyIds`, and replays via `api.submitCod(...)`.**
- [ ] **Step 4: Run test, verify PASS.**
- [ ] **Step 5: Commit** — `feat(cod): offline queue carries split for COD submit`

---

### Task B10: Changelog + full verification

**Files:**
- Modify: `docs/CHANGELOG.md`

- [ ] **Step 1: Add a `## 2026-12-25` entry describing the split-COD settlement feature (cash vs electronic, link method, slip, temporary gating).**
- [ ] **Step 2: Run the whole app test suite** — Run: `flutter test` → all PASS; `flutter analyze` → clean.
- [ ] **Step 3: Run the backend COD suites** — Run: `python manage.py test fleet ezzy_api driver_api workforce` (COD tests) → PASS.
- [ ] **Step 4: Commit** — `docs(cod): changelog for split-payment COD settlement`

---

## Notes

- Tasks A1–A6 are backend and can ship/verify independently of the app. B-tasks consume A's contract but each degrades gracefully if a field is absent (Review Focus line 1), so the app can be developed against the mock service before the backend deploys.
- The temporary gate (B1) is the single lever to re-enable card/link/ATM later; no logic depends on them being disabled.
