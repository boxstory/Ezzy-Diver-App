# Design: ZONE/ST/BLDG grid, task detail sheet, Edit Loc & AI Parse

Date: 2026-12-21
Status: Draft for review
Scope: EzzyDriverApp (Flutter) + `ezzydelivery` Django `driver_api`

## 1. Goal

Bring the Flutter driver app's Tasks experience to parity with the PWA:

1. Show the structured **ZONE / ST / BLDG** grid (+ area/neighbourhood and a
   precision/"By Staff" badge) on tasks, instead of only a flattened address
   string.
2. Replace the tall inline task card with a **compact summary card that opens a
   task detail bottom sheet** (PWA pattern): full detail + lifecycle actions.
3. Add **Edit Loc** (driver corrects the delivery pin) and **AI Parse** (driver
   re-parses a messy free-text address) as functional in-app actions.

Non-goals (tracked separately): the New/Assigned/Active/History tab split and
the Area/Zone/Status filter chips; "Online Paid" payment-status surfacing.

## 2. Key finding — the data already exists server-side

`driver_api/contract.py::serialize_order` already resolves the structured
components and then **throws them away** by flattening into one string:

- `delivery/selectors.py::task_destination` returns
  `(zone, street, building, unit, area, latitude, longitude, address_text, is_customer)`.
- `task_origin` / the pickup record returns the store `label`, `contact_phone`
  and **`office_phone`**.
- `format_address(zone, street, building, unit, text)` collapses them into
  `dropoff.address`.
- Precision is the order's **`coords_accuracy`** field
  (`exact`, `street`, `landmark`, `zone_center`, `by_customer`, `by_staff`,
  `by_driver`, `ai_estimate` — orders migration 0051).
- The AI address parser already exists: `ai_agent/tools/address_tools.py`.

So the grid is **exposing existing fields**; Edit Loc and AI Parse **reuse
existing write + AI code**. No new parsing or geocoding is invented here.

## 3. Backend changes (`driver_api`)

### 3.1 Extend the Order contract (backward compatible)

`serialize_order` keeps `dropoff.address` (flattened) and **adds** a structured
block. New fields are additive — old app builds ignore them.

```jsonc
"dropoff": {
  "address": "Zone 74, Building 43 — Umm Enaig",   // unchanged
  "city": "Umm Enaig",
  "zip": "74",
  "location": {"lat": 25.3, "lng": 51.5},
  "window": { ... },
  "place": {                   // NEW
    "zone": "74",
    "street": null,
    "building": "43",
    "unit": null,
    "area": "Rawdat Bu Fadala",
    "precision": "by_staff",   // raw coords_accuracy
    "isCustomer": true
  }
},
"pickup": {
  "address": "...", "city": "...", "zip": "...", "location": null, "window": { ... },
  "place": { "zone": "...", "street": null, "building": null, "area": "...",
             "precision": null, "isCustomer": false },
  "store": {                   // NEW
    "name": "Maven Abaya Store",
    "officePhone": "+97450092863"
  }
}
```

- `place.*` values come straight from `task_destination` / `_origin_place`.
- `precision` is the raw `coords_accuracy` string; the app maps it to a badge
  (§4.3). Null when unknown.
- `store.name` = pickup `label`; `store.officePhone` = `e164_qatar(office_phone)`.
- Implementation: add a `_place(dest)` and `_store(origin)` helper in
  `contract.py`; preload the relations they read (keep the "only preloadable
  relations" rule in the module docstring).

### 3.2 `POST /orders/{id}/location` — Edit Loc

Driver corrects the delivery pin and/or zone/street/building.

- Body: `{ "lat": 25.31, "lng": 51.49, "zone": "74", "street": "12",
  "building": "43", "unit": null }` — all optional except at least lat+lng OR
  one of zone/street/building.
- Writes `dl_latitude`/`dl_longitude` (and zone/street/building when given) on
  the order's delivery address, sets `coords_accuracy = 'by_driver'`, records an
  `OrderStatusHistory`-style audit entry (reuse existing history write).
- Returns the updated `Order`.
- Server rules (mirror the existing ones in docs/API.md §"Server rules"):
  ownership from token (403 otherwise); only on orders that are
  `pending`/`in_progress`/`postponed` (409 on finalised); validate lat∈[-90,90],
  lng∈[-180,180], numeric zone/building (422); idempotent.
- View: `OrderEditLocationView` in `views_orders.py`, wired in `driver_api/urls.py`.

### 3.3 `POST /orders/{id}/parse` — AI Parse (preview, no persist)

Driver pastes/edits a messy address; server returns structured parts to confirm.

- Body: `{ "text": "building 43 zone 74 rawdat bu fadala" }`.
- Reuses `ai_agent/tools/address_tools.py`; returns
  `{ "zone": "74", "street": null, "building": "43", "unit": null,
     "area": "Rawdat Bu Fadala", "confidence": 0.82 }`.
- **Does not persist** — it is a preview. The driver reviews the parsed parts,
  then confirms via §3.2 `/location` (which is what actually writes). This keeps
  the AI out of the write path and makes the flow auditable.
- Guards: ownership (403); per-driver + per-order rate limit (e.g. 10/min) to
  cap AI cost; 422 on empty text; 503 (with `{message}`) when the AI backend is
  down, so the app can fall back to manual entry.
- View: `OrderParseAddressView` in `views_orders.py`.

### 3.4 Docs

Update `docs/API.md`: the new `place`/`store` fields and the two endpoints,
including the server rules above.

## 4. Flutter changes

### 4.1 Model (`lib/models/order.dart`)

Add a nullable value type and wire it in (all fields optional → old servers and
the mock keep working):

```dart
class Place {
  final String? zone, street, building, unit, area, precision;
  final bool isCustomer;
  // Place.fromJson(Map?) -> null when absent
}
class Store { final String name; final String? officePhone; }
```

- `Order` gains `dropoffPlace`, `pickupPlace`, `pickupStore` (all nullable).
- `fromJson` reads `dropoff.place`, `pickup.place`, `pickup.store`; `toJson`
  round-trips them (offline cache stays lossless — honour the existing
  "fromJson(toJson()) == order" guarantee).

### 4.2 API service

- `ApiService` (interface) + `RestApiService` + `EzzyApiService`:
  `Future<Order> editLocation(String id, {double? lat, double? lng, String? zone, String? street, String? building, String? unit})`
  and `Future<ParsedAddress> parseAddress(String id, String text)`.
- `MockApiService`: implement both so widget tests and `--mock` dev work —
  `parseAddress` returns a canned parse; `editLocation` echoes an updated order
  with `precision: 'by_driver'`.
- Offline: route `editLocation` through the existing `OfflineQueue` (it is a
  mutation and must survive a flaky link, like status/fail/postpone).
  `parseAddress` is **online-only** (AI, non-deterministic) — show a clear
  "needs connection" message when offline.

### 4.3 Precision → badge mapping (shared helper)

```
by_staff            -> "By Staff"    (success tone)   // shown literally (Q1)
exact | by_driver   -> "Exact"       (success tone)
street | landmark   -> "Street"      (info tone)
zone_center | ai_estimate -> "Zone est." (warning tone)
by_customer         -> "By Customer" (neutral tone)
null / other        -> no badge
```

Decision (Q1): the PWA's `coords_accuracy == 'by_staff'` is shown as its own
literal **"By Staff"** chip, not folded into "Exact".

### 4.4 UI: compact card + detail sheet

- **`TaskCard` (slimmed)** — summary only: status pill, order id/date, customer
  name + Call/WhatsApp, a one-line address with the **ZONE/ST/BLDG grid** and
  precision badge, collect amount + note indicator. Whole card is tappable →
  opens the sheet. Keeps `collect`/`note`/`refund` visible (see §6 tests).
- **`TaskDetailSheet` (new, `showModalBottomSheet`, draggable)** — mirrors PWA
  screenshot 1: DELIVERED/… header + close, Task#/Date/Collect, Customer +
  Call/WhatsApp, Pickup-from (store name + office phone + Maps), Deliver-to
  (ZONE/ST/BLDG grid + area + precision badge + Maps), an action row
  **Waze · Maps · Edit Loc · AI Parse**, Earnings, Notes, and the lifecycle
  buttons (**Start / Delivered / Failed / Postpone**) moved here from the card.
- **ZoneGrid widget** — three (or four, with Unit) bordered cells
  `ZONE 74 / ST — / BLDG 43`, matching the PWA; `—` for a missing part.
- **Edit Loc** — opens a map pin editor (reuse `geolocator` + an external/inline
  map); on save calls `editLocation`. Minimal v1 = numeric zone/street/building
  fields + "use my current GPS" for lat/lng, to avoid shipping a full map
  picker first.
- **AI Parse** — a text field pre-filled with the current address → calls
  `parseAddress` → shows the parsed grid for confirmation → on confirm calls
  `editLocation` with the parsed parts.
- Waze deep link: `https://waze.com/ul?ll=<lat>,<lng>&navigate=yes` (new, easy).

## 5. Delivery phases (each independently shippable & testable)

- **Phase A — Expose + display (read-only).** Backend `place`/`store` fields;
  Flutter model + ZoneGrid in the (still-inline) card. Smallest visible win.
- **Phase B — Detail sheet.** Slim the card; build `TaskDetailSheet`; move
  actions into it; update tests.
- **Phase C — Edit Loc.** `/location` endpoint + offline queue + pin/field editor.
- **Phase D — AI Parse.** `/parse` endpoint + confirm flow + rate limiting.

Phases A–B are pure presentation of existing data; C–D add write/AI surface.

## 6. Tests

- Django: `serialize_order` emits `place`/`store`; `/location` ownership +
  validation + finalised-order 409 + idempotency; `/parse` ownership + rate
  limit + 503 fallback.
- Flutter model: `fromJson`/`toJson` round-trip with and without `place`/`store`.
- Widget: **update `test/cod_display_test.dart`** — it currently asserts
  Collect/note/refund on the inline card; with the sheet pattern it must tap the
  card first, then assert inside the sheet. (This is the one existing test the
  redesign changes.)
- Widget: ZoneGrid renders parts and `—` fallbacks; detail sheet shows
  store/office-phone/precision; Edit Loc & AI Parse call the provider (mock).
- Provider: `editLocation` enqueues offline; `parseAddress` errors cleanly offline.

## 7. Risks & resolved decisions

- **Q1 (precision label) — RESOLVED:** show a literal **"By Staff"** chip for
  `coords_accuracy == 'by_staff'` (see §4.3).
- **Q2 (Edit Loc v1) — RESOLVED:** ship Edit Loc with numeric
  zone/street/building fields + a "use my GPS" button; the draggable **map
  picker is a fast-follow** (a later phase, not Phase C).
- **Q3 (AI cost) — RESOLVED:** proceed with a per-driver/per-order rate limit of
  10/min and `ai_agent` exposed to the driver token.
- **Backend coupling:** `task_destination`/`_origin_place` must stay the single
  source of the structured parts; the app must not re-parse `address`.
- **Reversibility:** every change is additive — the contract keeps `address`,
  so a mixed fleet (old app + new server, or vice-versa) keeps working.

## 8. Out of scope (future)

New/Active/History tabs + filter chips, "Online Paid" status, in-app note
authoring (needs a write endpoint), and a full draggable-map location picker.
