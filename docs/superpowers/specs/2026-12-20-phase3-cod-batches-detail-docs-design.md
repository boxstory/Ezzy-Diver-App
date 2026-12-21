# Phase 3 — COD Submit, Hub Batches, Detail Pages, Vehicles & Documents (Design)

**Status:** design (autonomous `/goal` execution — "finish all phases")
**Spec date:** 2026-12-20
**Builds on:** Phase 2 (5-tab shell, Earnings/Notifications/Profile) + the real
Scan/COD tabs and live QR scanner added on branch
`phase2-nav-earnings-notifications-profile`. Same architecture: `ApiService`
interface → `MockApiService` / `RestApiService` / `EzzyApiService`; one
`ChangeNotifier` per feature; fleet widgets; money as display strings.

## Goal

Complete the remaining PWA-parity phases wired to the live Django
`/api/v1/driver/...` endpoints, mock mode preserved:

1. **COD reconciliation submit** — list pending COD, submit one or many to the office.
2. **Transaction & Settlement detail** pages (pushed from Earnings lists).
3. **Hub pickup batches** — list, detail, accept, advance status.
4. **Vehicles & Documents** — read (from profile) + document upload.

## Out of scope (hard constraints)

- **Real push *delivery*** — backend is read-only and has **no FCM/APNs send
  path** (token storage only). Cannot be done client-side. Remains deferred.
- **Vehicle add/edit** — no REST endpoint; only session-auth HTML views under
  `/fleet/`. Phase 3 shows vehicles **read-only**.
- Avatar upload, maps/turn-by-turn, live on-device smoke test (USB + backend).

## Global constraints (unchanged)

- Money fields are backend **display strings** (`str(Decimal)`), stored verbatim.
- Token auth (`Authorization: Token <k>`), trailing slash on every path,
  errors `{"error": "..."}`, 401 → `onUnauthorized`. No pagination.
- All 3 concrete `ApiService` impls implement every new method.
- Full suite stays green; `flutter analyze` clean after each task.

## Backend contracts (mapped from `ezzy_api/{urls,views,serializers}.py`)

### COD
- `GET driver/cod/pending/` → `{count (int), total_pending_cod (str money),
  tasks:[{task_id (int), task_number (str), order_number (str|null),
  customer_name (str|null), cod_collected_amount (str money),
  cod_collected_at (ISO|null)}]}`.
- `POST driver/cod/submit/` body `{task_id (int, req), payment_method
  (cash|pos|fawran|bank|atm, default cash), notes?}` → 200 `{success, transaction_code,
  task_id, task_number, cod_amount (str), cod_in_hand (str), submitted_at (ISO)}`.
- `POST driver/cod/submit-bulk/` body `{task_ids (list[int], req, non-empty),
  payment_method (cash|bank|atm|fawran — NOT pos, default cash), notes?}` → 201
  `{transaction_code, submitted_amount (str), payment_method, cod_in_hand_before (str),
  cod_in_hand_after (str), tasks_settled (int), submitted_at (ISO)}`.

### Hub batches
- `GET driver/hub-batches/` → **bare JSON array** of `{id (int), batch_number,
  status, order_count (int), driver_earnings (str money), pickup_location_title,
  pickup_lat, pickup_lon, hub_warehouse_name, hub_warehouse_address, hub_lat,
  hub_lng (all str|null), orders:[{order_number, customer_name}]}`.
- `GET driver/hub-batches/<id>/` → same + `notes (str)` and richer
  `orders:[{order_number, customer_name, customer_address, cod_amount (raw)}]`.
- `POST driver/hub-batches/<id>/accept/` (no body; only when status==assigned)
  → `{success:true, status:"accepted"}`.
- `POST driver/hub-batches/<id>/status/` body `{status}` (next of
  accepted→in_progress→arrived→collected→at_hub) → `{success:true, status}`.

### Detail
- `GET driver/transactions/<code>/` → the list item fields **plus** `notes`.
- `GET driver/settlements/<code>/` → list item fields **plus**
  `total_delivery_charges (str)`, `notes`, and `transactions:[{transaction_code,
  transaction_type, transaction_type_display, amount (str), description,
  created_at}]`.

### Vehicles & Documents
- Read: nested in `GET driver/profile/` under `driver_vehicle` /
  `driver_document` (model `fields='__all__'`).
  - Vehicle: `{id, vehicle_type, vehicle_no, vehicle_model, vehicle_color,
    vehicle_status (active|inactive), vehicle_photo, vehicle_date}`.
  - Document: `{id, document_type (QID|Driving License|Passport|National
    Identification), document_no, document_issued_from, document_expiry_date,
    document_file, document_file_back}`.
- Upload: `POST driver/documents/upload/` **multipart** `{document_type (req),
  document_no (req), document_expiry_date? (YYYY-MM-DD), document_file? (file),
  document_file_back? (file)}` → `{document_id, document_type, document_no,
  document_expiry_date, action (created|updated), status:"pending_review", message}`.

## New models

- **CodPending** holder `{count (int), totalPendingCod (str), tasks:[CodPendingTask]}`;
  **CodPendingTask** `{taskId (int), taskNumber, orderNumber?, customerName?,
  codCollectedAmount (str), codCollectedAt (DateTime?)}`.
- **CodSubmitResult** `{transactionCode, codAmount (str), codInHand (str),
  tasksSettled (int), submittedAt (DateTime?)}` — unifies single (tasksSettled=1,
  codAmount=cod_amount) and bulk (codAmount=submitted_amount, codInHand=after).
- **HubBatch** `{id (int), batchNumber, status, orderCount (int),
  driverEarnings (str), pickupLocationTitle?, hubWarehouseName?,
  hubWarehouseAddress?, notes?, orders:[HubBatchOrder]}`; **HubBatchOrder**
  `{orderNumber, customerName, customerAddress?, codAmount? (str)}`. (Lat/lon kept
  optional, not surfaced in UI this phase.)
- Extend **Transaction** with `notes (String?)` (detail-only).
- Extend **Settlement** with `totalDeliveryCharges (String?)`, `notes (String?)`,
  `transactions (List<Transaction>)` (detail-only; empty on list items).
- **DriverVehicle** `{id (int), vehicleType, vehicleNo?, vehicleModel?,
  vehicleColor?, vehicleStatus, vehiclePhoto?, vehicleDate (DateTime?)}`.
- **DriverDocument** `{id (int), documentType?, documentNo, issuedFrom?,
  expiryDate (DateTime?), fileUrl?, fileBackUrl?}`.
- Extend **DriverProfile** to parse `vehicles:[DriverVehicle]` and
  `documents:[DriverDocument]` from the nested profile lists (keep the existing
  counts as `vehicles.length` / `documents.length`).

## New ApiService methods

```dart
Future<CodPending>       getPendingCod();
Future<CodSubmitResult>  submitCod(int taskId, {String paymentMethod = 'cash', String? notes});
Future<CodSubmitResult>  submitCodBulk(List<int> taskIds, {String paymentMethod = 'cash', String? notes});
Future<Transaction>      getTransaction(String code);      // detail (+notes)
Future<Settlement>       getSettlement(String code);       // detail (+transactions)
Future<List<HubBatch>>   getHubBatches();
Future<HubBatch>         getHubBatch(int id);
Future<void>             acceptHubBatch(int id);
Future<String>           updateHubBatchStatus(int id, String status); // returns new status
Future<String>           uploadDocument({required String documentType, required String documentNo,
                             String? expiry, String? frontPath, String? backPath}); // returns action
```

- Ezzy `submitCod`/`submitCodBulk` post the documented body; both map to
  `CodSubmitResult`. Bulk omits `pos` from the picker.
- `getHubBatches` parses the **bare array**; `updateHubBatchStatus` returns the
  server's new status string.
- `uploadDocument` uses a multipart POST (files optional); returns `action`.
- Vehicles/documents read needs no new method — they ride `getProfile()`.

## Providers

- **CodReconcileProvider** — `load()` (getPendingCod), selection set of task ids,
  `submitSelected(paymentMethod, notes)` (single if one, bulk if many),
  optimistic removal of settled tasks, `error`/`isLoading`/`isSubmitting`.
- **HubBatchesProvider** — `load()`, `accept(id)`, `advance(id, status)` with
  reload; `error`/`isLoading`.
- Detail pages fetch on demand via a tiny `FutureBuilder`-style local load (no
  global provider needed) OR a small `DetailProvider`. Use local `late Future`
  in the screen state for simplicity.
- Vehicles/Documents reuse **ProfileProvider** (already loads the profile);
  document upload calls the API then `ProfileProvider.load()` to refresh.

## Screens & entry points

- **CodReconcileScreen** (pushed from the COD tab via a "Settle COD" button):
  list pending tasks with checkboxes + per-task amount, a payment-method
  selector, select-all, and Submit (single or bulk). Success → snackbar +
  refresh. Minimal edit to the existing `cod_screen.dart` (add the button).
- **TransactionDetailScreen** (pushed from EarningsScreen txn tap): all fields +
  notes + the running balances.
- **SettlementDetailScreen** (pushed from EarningsScreen settlement tap):
  breakdown (gross/deductions/bonuses/net), dates, and the nested transactions.
- **HubBatchesScreen** (pushed from a Home "Hub pickups" entry): list of batches
  with status badge + order count + earnings; tap → **HubBatchDetailScreen**
  with the orders, Accept (when assigned), and an Advance-status action.
- **VehiclesDocumentsScreen** (pushed from the Profile menu): vehicles list
  (read-only) + documents list with expiry, and an "Upload / update document"
  form (type, number, expiry, pick front/back image) → `uploadDocument`.

## Error / empty / behavior

Mirror Phase 2: spinner on first load; `ApiException` with no data → message +
Retry; populated screen keeps data; COD submit and batch actions show a
snackbar on success and on failure. Money rendered via existing `fmt` helpers.

## Testing

- **Model tests:** fromJson for each new model incl. string-money passthrough,
  null safety, ISO dates; Transaction/Settlement detail extras; DriverProfile
  vehicles/documents parsing.
- **Adapter tests** (`EzzyApiService`, MockClient): each method → right
  path/verb/body/Token header; COD single vs bulk bodies; hub-batches bare
  array; status update returns new status; multipart upload returns action.
- **Mock tests:** mock returns non-empty demo data (pending COD tasks, hub
  batches, detail objects) so demo mode renders and submit mutates state.
- **Provider tests:** CodReconcileProvider load→select→submit removes settled;
  HubBatchesProvider accept/advance; error paths.
- **Widget smoke tests:** each new screen renders its key sections with the mock.
- Full suite green; `flutter analyze` clean.

## Execution note

Large phase. Tasks: (1) models, (2) API methods across interface+mock+rest+ezzy,
(3) providers, (4) COD reconcile screen, (5) detail pages, (6) hub batches
screens, (7) vehicles/documents screen + entry points, (8) integration (analyze
+ suite + APK). Executed inline with TDD, per-task commits, re-checking the tree
for the concurrent session before each commit.
