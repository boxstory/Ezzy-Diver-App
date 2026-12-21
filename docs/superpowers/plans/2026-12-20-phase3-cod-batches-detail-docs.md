# Phase 3 Implementation Plan

**Spec:** docs/superpowers/specs/2026-12-20-phase3-cod-batches-detail-docs-design.md

**Goal:** COD submit, transaction/settlement detail, hub pickup batches, and
vehicles/documents — wired to live Django endpoints, mock mode preserved.

## Global Constraints
- Money = display strings, verbatim. Token auth, trailing-slash paths, no pagination.
- Every new `ApiService` method implemented in Mock, Rest, and Ezzy.
- Suite green + analyze clean after each task; per-task commit; re-check tree for the concurrent session before each commit.

## Review Focus
- COD submit: single vs bulk body shape (`task_id` vs `task_ids`; `pos` excluded from bulk); success removes settled tasks; amount never sent by client.
- Hub batches parsed from a **bare array** (not wrapped); status-advance returns the new status.
- Detail endpoints add fields over list items (notes; settlement transactions) — null-safe when absent.
- Document upload is multipart; files optional; returns `action`.
- DriverProfile vehicles/documents parse from nested lists; empty lists → empty UI.

## Tasks
- [ ] **Task 1: Models.** `cod_pending.dart` (CodPending + CodPendingTask), `cod_submit_result.dart`, `hub_batch.dart` (HubBatch + HubBatchOrder), `driver_vehicle.dart`, `driver_document.dart`; extend `transaction.dart` (+notes), `settlement.dart` (+totalDeliveryCharges, notes, transactions), `driver_profile.dart` (+vehicles, +documents). Tests: `test/phase3_models_test.dart`.
- [ ] **Task 2: ApiService methods (interface + Mock + Rest + Ezzy).** 10 methods per spec. Mock returns demo data (≥2 pending COD tasks, ≥1 hub batch, detail objects, mutating submit). Rest = conventional paths. Ezzy = real paths/verbs/bodies incl. multipart upload. Tests: `test/mock_phase3_test.dart`, extend `test/ezzy_api_service_test.dart` (→ `test/ezzy_phase3_test.dart`).
- [ ] **Task 3: Providers.** `CodReconcileProvider` (load/select/submitSelected→removes settled), `HubBatchesProvider` (load/accept/advance). Tests: `test/phase3_providers_test.dart`.
- [ ] **Task 4: CodReconcileScreen** + "Settle COD" entry on cod_screen. Widget test.
- [ ] **Task 5: TransactionDetailScreen + SettlementDetailScreen** + taps from EarningsScreen. Widget tests.
- [ ] **Task 6: HubBatchesScreen + HubBatchDetailScreen** + Home entry point. Widget tests.
- [ ] **Task 7: VehiclesDocumentsScreen** (read vehicles/documents + upload form) + Profile entry. Widget test.
- [ ] **Task 8: Integration.** analyze clean, full suite green, debug APK. Final review + fix.

## Notes
Out of scope: real push delivery (no backend send path), vehicle add (no REST), avatar upload, maps, live smoke test.
