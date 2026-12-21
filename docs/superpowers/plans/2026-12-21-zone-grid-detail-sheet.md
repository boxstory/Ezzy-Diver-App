# ZONE/ST/BLDG grid, task detail sheet, Edit Loc & AI Parse — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Bring the Flutter Tasks screen to PWA parity — structured ZONE/ST/BLDG grid with a precision chip, a tap-opened task detail sheet, and functional Edit Loc + AI Parse — by exposing data the Django backend already resolves and reusing its write/AI code.

**Architecture:** Additive, backward-compatible `driver_api` Order contract (keeps `dropoff.address`, adds a `place`/`store` block). Two new driver endpoints follow the existing `DriverApiView` pattern. The Flutter app gains nullable `Place`/`Store` model fields, two `ApiService` methods (one offline-queued, one online-only), a `ZoneGrid` widget and a `TaskDetailSheet`. Delivered in four independent phases (A expose+display, B sheet, C Edit Loc, D AI Parse).

**Tech Stack:** Django (`ezzydelivery/driver_api`, DRF-style `DriverApiView`), Flutter (provider, http, url_launcher, geolocator), `ai_agent/tools/address_tools.py`.

**Spec:** `docs/superpowers/specs/2026-12-21-zone-grid-detail-sheet-design.md`

**Repos:** backend `c:/00-web-dev/django-ezzydelivery/ezzydelivery`; app `c:/00-web-dev/django-ezzydelivery/EzzyDriverApp`.

## Global Constraints

- Contract is **additive**: `dropoff.address` (flattened) stays; new fields are optional. A mixed fleet (old app/new server or vice-versa) must keep working.
- Flutter: null-safe; every new JSON field is optional and defaults to null; preserve the existing `Order.fromJson(toJson()) == order` round-trip (offline cache is lossless).
- Backend: driver identity from the token, never the request body (403 on mismatch); reuse `ApiError` + `DriverApiView`; times are UTC `...Z` via `iso_z`; money is a Decimal string via `_money`; phones via `e164_qatar`.
- Precision → chip (spec §4.3): `by_staff`→"By Staff" (success), `exact`/`by_driver`→"Exact" (success), `street`/`landmark`→"Street" (info), `zone_center`/`ai_estimate`→"Zone est." (warning), `by_customer`→"By Customer" (neutral), else none.
- Edit Loc sets `coords_accuracy='by_driver'`; AI Parse never persists (preview only, confirm via Edit Loc).
- No new heavy Flutter deps this cycle (draggable map picker is a later fast-follow; v1 uses number fields + current-GPS button).
- Tests: app `C:\dev\flutter\bin\flutter.bat test`; backend `python manage.py test driver_api` (base class `ApiTestCase` in `driver_api/testing.py`, tests in `driver_api/tests_*.py`).

## Review Focus

- **Missing/null `place`** (old server, or hub/return legs where `is_customer` is false): grid renders "—" per missing part and no precision chip — never crashes. → Task A3.
- **Unknown `coords_accuracy`** value (not in the §4.3 map): no chip, not an error. → Task A3.
- **Edit Loc on a finalised order** (delivered/failed): endpoint 409, app surfaces the message, no optimistic corruption. → Task C1, C2.
- **parseAddress while offline**: clear "needs connection" message, nothing queued, manual entry still available. → Task C2/D3.
- **AI parse rate-limit / backend down** (429/503): app shows the message and the manual Edit Loc path still works. → Task D1, D3.
- **Non-customer destination** (return-to-client / hub leg): recipient has no customer phone; sheet hides Call/WhatsApp and the grid still renders. → Task B1.

---

## Phase A — Expose structured fields + show the grid

### Task A1: Backend — `place` + pickup `store` in the Order contract

**Files:**
- Modify: `driver_api/contract.py` (add `_place`, `_store`; extend `dropoff`/`pickup` in `serialize_order`)
- Modify: `docs/API.md` (document the new fields)  *(app repo)*
- Test: `driver_api/tests_contract_place.py`

**Interfaces:**
- Produces (JSON): `dropoff.place = {zone,street,building,unit,area,precision,isCustomer}`; `pickup.place = {...}`; `pickup.store = {name, officePhone}`. `precision` is the raw `order` `coords_accuracy` string or null. Values from `task_destination`/`_origin_place` and the pickup record's `office_phone`.

- [ ] **Step 1: Write the failing test** in `driver_api/tests_contract_place.py` (subclass `ApiTestCase`): build a customer-destination task with zone/building/area and `coords_accuracy='by_staff'`, a pickup with a title and `office_phone`; call `serialize_order(task, now=...)`; assert `data['dropoff']['place'] == {'zone':'74','street':None,'building':'43','unit':None,'area':'Rawdat Bu Fadala','precision':'by_staff','isCustomer':True}` and `data['pickup']['store']['officePhone'].startswith('+974')` and `data['dropoff']['address']` is unchanged (still the flattened string).
- [ ] **Step 2: Run** `python manage.py test driver_api.tests_contract_place -v 2` — Expected: FAIL (`KeyError: 'place'`).
- [ ] **Step 3: Implement** `_place(dest)` and `_store(task, order)` in `contract.py` and add `'place'`/`'store'` keys in `serialize_order`. `_place` reads the `RouteDestination` namedtuple fields; `precision` = `order.coords_accuracy or None` for the customer destination, else None. `_store` returns `{'name': origin_label, 'officePhone': e164_qatar(office_phone) or None}` using `_merchant_pickup`. Keep the module's "only preloadable relations" rule.
- [ ] **Step 4: Run** the test — Expected: PASS. Also run `python manage.py test driver_api` to confirm no contract regression.
- [ ] **Step 5: Commit** `feat(driver_api): expose structured place + pickup store in order contract`.

### Task A2: Flutter — `Place`/`Store` model + round-trip

**Files:**
- Modify: `lib/models/order.dart` (add `Place`, `Store`; `Order.dropoffPlace/pickupPlace/pickupStore`; `fromJson`/`toJson`)
- Test: `test/order_place_test.dart`

**Interfaces:**
- Produces: `class Place { String? zone,street,building,unit,area,precision; bool isCustomer; static Place? fromJson(Object?); Map toJson(); }`, `class Store { String name; String? officePhone; }`. `Order` gains `final Place? dropoffPlace, pickupPlace; final Store? pickupStore;`.

- [ ] **Step 1: Write the failing test** `test/order_place_test.dart`: `Order.fromJson` of a payload containing `dropoff.place` + `pickup.store` exposes `order.dropoffPlace!.zone == '74'`, `precision == 'by_staff'`, `pickupStore!.officePhone == '+97450092863'`; and `Order.fromJson(order.toJson())` equals the original (place/store preserved); and a payload with **no** `place`/`store` yields `dropoffPlace == null` without throwing.
- [ ] **Step 2: Run** `C:\dev\flutter\bin\flutter.bat test test/order_place_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** `Place`/`Store` and wire them into `Order.fromJson` (read `dropoff['place']`, `pickup['place']`, `pickup['store']`) and `toJson` (emit them when non-null).
- [ ] **Step 4: Run** the test — Expected: PASS.
- [ ] **Step 5: Commit** `feat(model): parse structured place + pickup store on Order`.

### Task A3: Flutter — `ZoneGrid` + precision chip, shown on the task card

**Files:**
- Create: `lib/widgets/zone_grid.dart` (`ZoneGrid`, `precisionChip(String?)`)
- Modify: `lib/widgets/task_card.dart` (render `ZoneGrid` + chip in the deliver-to block when `dropoffPlace != null`)
- Test: `test/zone_grid_test.dart`

**Interfaces:**
- Produces: `class ZoneGrid extends StatelessWidget { const ZoneGrid(this.place); final Place place; }` — three cells ZONE/ST/BLDG (Unit cell when `unit != null`), "—" for null parts. `Widget? precisionChip(String? precision)` → a `FleetBadge` per the §4.3 map, or null.

- [ ] **Step 1: Write the failing tests**: ZoneGrid with `zone:'74', building:'43', street:null` shows "74", "43" and a "—"; `precisionChip('by_staff')` yields a badge whose text is "By Staff"; `precisionChip('weird')` and `precisionChip(null)` return null.
- [ ] **Step 2: Run** `...flutter.bat test test/zone_grid_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** `ZoneGrid` (bordered cells using `context.ez`/`EzzyColors.radiusSm`, PWA-style labels) and `precisionChip`; in `task_card.dart` render them inside the Deliver-to block guarded by `order.dropoffPlace != null`.
- [ ] **Step 4: Run** `test/zone_grid_test.dart` and the existing `test/cod_display_test.dart` — Expected: PASS (card still shows Collect/note/refund).
- [ ] **Step 5: Commit** `feat(ui): ZONE/ST/BLDG grid + precision chip on task card`.

---

## Phase B — Task detail sheet (slim card → tap → sheet)

### Task B1: `TaskDetailSheet` with full detail + actions

**Files:**
- Create: `lib/widgets/task_detail_sheet.dart` (`showTaskDetail(BuildContext, Order)`, `TaskDetailSheet`)
- Modify: move the lifecycle action block (Start/Delivered/Failed/Postpone/Navigate) and the pickup-store/office-phone/Waze rows out of `task_card.dart` into the sheet (keep the action callbacks' logic identical).
- Test: `test/task_detail_sheet_test.dart`

**Interfaces:**
- Produces: `Future<void> showTaskDetail(BuildContext context, Order order)` (wraps `showModalBottomSheet`, draggable). The sheet consumes `OrdersProvider`/`DutyProvider` the same way the card did.

- [ ] **Step 1: Write the failing test**: pump a Scaffold, call `showTaskDetail` with an `in_progress` customer order; assert the sheet shows the customer name, ZoneGrid, pickup store name, a "Waze" affordance, and the **Delivered** + **Failed** buttons; for a return-to-client order (`dropoffPlace.isCustomer == false`, no phone) assert Call/WhatsApp are absent and it does not throw.
- [ ] **Step 2: Run** `...flutter.bat test test/task_detail_sheet_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** `TaskDetailSheet` mirroring the PWA detail layout; reuse `_CircleAction`, `ZoneGrid`, `precisionChip`, and the existing proof/deliver/fail/postpone logic verbatim (cut from `task_card.dart`). Add Waze deep link `https://waze.com/ul?ll=<lat>,<lng>&navigate=yes`.
- [ ] **Step 4: Run** the test — Expected: PASS.
- [ ] **Step 5: Commit** `feat(ui): task detail bottom sheet with full detail + actions`.

### Task B2: Slim the card to a summary that opens the sheet

**Files:**
- Modify: `lib/widgets/task_card.dart` (reduce to summary: status pill, id/date, customer + Call/WhatsApp, one-line address + ZoneGrid, collect badge + note indicator; wrap in `InkWell` → `showTaskDetail`)
- Modify: `test/cod_display_test.dart` (tap the card, then assert Collect/note/refund **in the sheet**)
- Test: `test/task_card_test.dart` (new: tapping opens the sheet)

**Interfaces:**
- Consumes: `showTaskDetail` (Task B1).

- [ ] **Step 1: Update the failing test** in `cod_display_test.dart`: after pumping the card, `await tester.tap(find.byType(TaskCard)); await tester.pumpAndSettle();` then keep the existing `find.textContaining('Collect')` / `'QAR 250.00'` / note / `'QAR 30.00'` assertions (now satisfied by the sheet). Add `test/task_card_test.dart` asserting the summary shows the customer name and the collect badge, and that a tap opens a `TaskDetailSheet`.
- [ ] **Step 2: Run** both — Expected: FAIL (card still full / no tap handler).
- [ ] **Step 3: Implement** the slimmed card + `InkWell` onTap → `showTaskDetail(context, order)`. Keep the collect badge + note indicator visible on the summary.
- [ ] **Step 4: Run** `test/cod_display_test.dart`, `test/task_card_test.dart`, and the full suite — Expected: PASS.
- [ ] **Step 5: Commit** `feat(ui): slim task card to a summary that opens the detail sheet`.

---

## Phase C — Edit Loc

### Task C1: Backend — `POST /orders/{id}/location`

**Files:**
- Modify: `driver_api/views_orders.py` (`OrderEditLocationView(DriverApiView)`)
- Modify: `driver_api/urls.py` (`orders/<str:order_id>/location`)
- Modify: `docs/API.md` *(app repo)*
- Test: `driver_api/tests_edit_location.py`

**Interfaces:**
- Produces: `POST /orders/{id}/location` body `{lat?,lng?,zone?,street?,building?,unit?}` → updated `Order`. Writes `dl_latitude/dl_longitude` (+ given zone/street/building/unit), sets `coords_accuracy='by_driver'`, writes an order-history audit row; 403 not-owner, 409 finalised, 422 bad values.

- [ ] **Step 1: Write failing tests**: owner edits an `in_progress` order → 200, response `dropoff.place.precision == 'by_driver'`, DB `coords_accuracy=='by_driver'`; non-owner → 403; delivered order → 409; `lat=999` → 422; empty body (nothing to change) → 422; resend same body → still 200 (idempotent).
- [ ] **Step 2: Run** `python manage.py test driver_api.tests_edit_location -v 2` — Expected: FAIL.
- [ ] **Step 3: Implement** the view following `OrderPostponeView` (same ownership lookup + `ApiError` + `serialize_order` response); validate ranges; update the delivery address record + `coords_accuracy`; reuse the existing order-history write helper.
- [ ] **Step 4: Run** the test + `python manage.py test driver_api` — Expected: PASS.
- [ ] **Step 5: Commit** `feat(driver_api): POST /orders/{id}/location (Edit Loc)`.

### Task C2: Flutter — `editOrderLocation` API + offline queue + provider

**Files:**
- Modify: `lib/services/api_service.dart` (interface), `lib/services/rest_api_service.dart`, `lib/services/ezzy_api_service.dart`, `lib/services/mock_api_service.dart`
- Modify: `lib/services/offline_queue.dart` (add `'edit_location'` case to `run`)
- Modify: `lib/state/orders_provider.dart` (`editLocation(...)` via `_apply`)
- Test: `test/edit_location_test.dart`

**Interfaces:**
- Produces: `Future<Order> editOrderLocation(String orderId, {double? lat, double? lng, String? zone, String? street, String? building, String? unit})`; `OrdersProvider.editLocation(String id, {...})` → optimistic `copyWith` + `_apply(id, 'edit_location', data, optimistic)`.

- [ ] **Step 1: Write failing tests**: `MockApiService.editOrderLocation` returns an order whose `dropoffPlace.precision == 'by_driver'`; `OrdersProvider.editLocation` offline adds one queue action of type `edit_location` and bumps `pendingCount`; `OfflineQueue.run` dispatches `'edit_location'` to `editOrderLocation`.
- [ ] **Step 2: Run** `...flutter.bat test test/edit_location_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** the interface method + all impls (Rest/Ezzy do `POST /orders/{id}/location`; Mock echoes), the `OfflineQueue.run` case, and `OrdersProvider.editLocation`.
- [ ] **Step 4: Run** the test + full suite — Expected: PASS.
- [ ] **Step 5: Commit** `feat(app): editOrderLocation API, offline queue + provider`.

### Task C3: Flutter — Edit Loc form in the detail sheet

**Files:**
- Modify: `lib/widgets/task_detail_sheet.dart` (an "Edit Loc" action → a form: zone/street/building/unit number fields + "Use my GPS" button)
- Test: `test/edit_location_test.dart` (extend)

**Interfaces:**
- Consumes: `OrdersProvider.editLocation`, `DutyProvider.locationFix()` (existing).

- [ ] **Step 1: Write the failing test**: open the sheet, tap "Edit Loc", enter zone "74" / building "43", submit; assert `OrdersProvider.editLocation` is called with `zone:'74', building:'43'` (use a spy/mock provider).
- [ ] **Step 2: Run** — Expected: FAIL.
- [ ] **Step 3: Implement** the form (an inline expand or nested sheet); "Use my GPS" calls `DutyProvider.locationFix()` and fills lat/lng; submit calls `editLocation`. Map picker intentionally deferred (fast-follow).
- [ ] **Step 4: Run** — Expected: PASS.
- [ ] **Step 5: Commit** `feat(ui): Edit Loc form in task detail sheet`.

---

## Phase D — AI Parse

### Task D1: Backend — `POST /orders/{id}/parse` (preview, rate-limited)

**Files:**
- Modify: `driver_api/views_orders.py` (`OrderParseAddressView(DriverApiView)`)
- Modify: `driver_api/urls.py` (`orders/<str:order_id>/parse`)
- Modify: `docs/API.md` *(app repo)*
- Test: `driver_api/tests_parse_address.py`

**Interfaces:**
- Produces: `POST /orders/{id}/parse` body `{text}` → `{zone,street,building,unit,area,confidence}`. Reuses `ai_agent/tools/address_tools.py`. No persistence. 403 not-owner, 422 empty text, 429 over rate limit (10/min/driver), 503 `{message}` when AI is down.

- [ ] **Step 1: Write failing tests** (mock `address_tools` so no real AI call): owner posts text → 200 with parsed parts; non-owner → 403; empty text → 422; 11th call within a minute → 429; parser raising → 503 with `{message}`.
- [ ] **Step 2: Run** `python manage.py test driver_api.tests_parse_address -v 2` — Expected: FAIL.
- [ ] **Step 3: Implement** the view: ownership check, rate limit (cache-based per driver+minute), call the address parser, map its result to the response, catch failures → 503.
- [ ] **Step 4: Run** the test + `python manage.py test driver_api` — Expected: PASS.
- [ ] **Step 5: Commit** `feat(driver_api): POST /orders/{id}/parse (AI address parse)`.

### Task D2: Flutter — `parseOrderAddress` API (online-only)

**Files:**
- Modify: `lib/services/api_service.dart`, `rest_api_service.dart`, `ezzy_api_service.dart`, `mock_api_service.dart`
- Create: `lib/models/parsed_address.dart` (`ParsedAddress`)
- Test: `test/parse_address_test.dart`

**Interfaces:**
- Produces: `class ParsedAddress { String? zone,street,building,unit,area; double? confidence; static ParsedAddress fromJson(Map); }`; `Future<ParsedAddress> parseOrderAddress(String orderId, String text)`. Not routed through `OfflineQueue` (online-only; throws `ApiException` when offline).

- [ ] **Step 1: Write failing tests**: `MockApiService.parseOrderAddress('..', 'zone 74 building 43')` returns `zone=='74', building=='43'`; `ParsedAddress.fromJson` maps fields + confidence.
- [ ] **Step 2: Run** `...flutter.bat test test/parse_address_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** `ParsedAddress`, the interface method + impls (Rest/Ezzy `POST /orders/{id}/parse`; Mock canned parse).
- [ ] **Step 4: Run** the test + full suite — Expected: PASS.
- [ ] **Step 5: Commit** `feat(app): parseOrderAddress API + ParsedAddress model`.

### Task D3: Flutter — AI Parse flow in the sheet

**Files:**
- Modify: `lib/widgets/task_detail_sheet.dart` ("AI Parse" action: text field prefilled with `order.address` → parse → show parsed grid → confirm → `editLocation`)
- Test: `test/parse_address_test.dart` (extend, widget-level)

**Interfaces:**
- Consumes: `ApiService.parseOrderAddress`, `OrdersProvider.editLocation`.

- [ ] **Step 1: Write the failing test**: open sheet → "AI Parse" → enter text → tap Parse (mock returns zone 74 / building 43) → the parsed grid shows 74/43 → tap Confirm → `editLocation(zone:'74', building:'43')` called. Also: when parse throws (offline/503), a message shows and `editLocation` is **not** called.
- [ ] **Step 2: Run** — Expected: FAIL.
- [ ] **Step 3: Implement** the flow; errors show a SnackBar and leave manual Edit Loc available.
- [ ] **Step 4: Run** `test/parse_address_test.dart` + full `flutter test` + `python manage.py test driver_api` — Expected: PASS.
- [ ] **Step 5: Commit** `feat(ui): AI Parse → confirm → Edit Loc flow in detail sheet`.

---

## Self-review notes

- **Spec coverage:** §3.1→A1; §3.2→C1; §3.3→D1; §3.4→A1/C1/D1 (docs); §4.1→A2; §4.2→C2/D2; §4.3→A3; §4.4 card/sheet→A3/B1/B2, Edit Loc→C3, AI Parse→D3, Waze→B1; §6 tests distributed; phases A–D map to the four phase groups. §8 out-of-scope untouched.
- **Review Focus:** each line maps to a named task + test (A3 null/unknown place; C1/C2 finalised 409; C2/D3 offline; D1/D3 rate limit; B1 non-customer).
- **Type consistency:** `Place`/`Store`/`ParsedAddress`, `editOrderLocation`, `parseOrderAddress`, `showTaskDetail`, `ZoneGrid`, `precisionChip`, queue type `'edit_location'` used identically across tasks.
