# Phase 2 — PWA Parity Implementation Plan

**Spec:** docs/superpowers/specs/2026-12-19-phase2-nav-features-design.md

**Goal:** Native-adapt the driver PWA — navy re-skin, PWA-faithful 5-tab shell
(Home/Tasks/Scan/COD/Profile), Earnings & Notifications pushed pages, Profile +
Settings + Help, wired to live Django endpoints, mock mode preserved.

## Global Constraints

- Money fields are **display strings** (backend `str(Decimal)`), stored verbatim.
- Token auth (`Authorization: Token <k>`); 401 → `onUnauthorized`.
- All concrete `ApiService` impls (Mock, Rest, Ezzy) implement every new method.
- No pagination. Lists hold full sets.
- Keep the full suite green and `flutter analyze` clean after each task.

## Review Focus (inputs the tests must exercise)

- Money strings with/without decimals and missing/null money fields → no crash.
- Null/absent nested objects (profile, order, active_task) → safe defaults.
- `markNotificationsRead` with ids vs none (mark-all) → correct body + count.
- `setAvailability` → posts status then re-reads profile.
- `getEarningsSummary` merges dashboard + performance (two GETs).
- Empty lists → empty-state UI, not errors.

## Tasks

- [ ] **Task 1: Navy theme + palette.** `lib/theme.dart` → navy `ColorScheme`,
  `EzzyColors` const palette (primary/navy/gold/semantic/neutrals/radii).
  Test: `test/theme_test.dart` asserts primary==navy, palette constants exist.
- [ ] **Task 2: Models.** `lib/models/{driver_profile,transaction,settlement,
  driver_stats,app_notification}.dart` + `NotificationsPage` holder. TDD
  `fromJson` each incl. string-money passthrough, null safety, ISO dates,
  DriverStats dashboard+performance merge. Tests: `test/phase2_models_test.dart`.
- [ ] **Task 3: ApiService methods (interface + Mock + Rest).** Add 7 abstract
  methods; implement in `MockApiService` (demo data) and `RestApiService`
  (generic paths). Tests: `test/mock_phase2_test.dart` (mock returns non-empty).
- [ ] **Task 4: EzzyApiService methods.** Implement the 7 against real endpoints
  (`dashboard/`, `performance-metrics/`, `transactions/`, `settlements/`,
  `notifications/`, `notifications/mark-read/`, `profile/`, `status/`);
  `getEarningsSummary` merges two GETs; `setAvailability` posts+re-reads.
  Tests: extend `test/ezzy_api_service_test.dart`.
- [ ] **Task 5: Providers.** `HomeProvider`, `EarningsProvider`,
  `NotificationsProvider`, `ProfileProvider` mirroring `AuthProvider`. TDD
  load→populate→clear, `ApiException`→error, mark-read updates unread count.
  Tests: `test/phase2_providers_test.dart`.
- [ ] **Task 6: Shared fleet widgets.** `lib/widgets/fleet/` — `FleetCard`,
  `FleetStatTile`, `FleetBadge`, `FleetListItem`, `FleetWalletCard`, `FleetEmpty`,
  `SectionHeader`. Smoke widget test they render. Test: `test/fleet_widgets_test.dart`.
- [ ] **Task 7: HomeShell + placeholders + Tasks extraction.** `HomeShell`
  (5-tab bottom nav + header bell w/ unread badge), extract current dashboard
  body into `TasksScreen`, add `ScanPlaceholder`/`CodPlaceholder`. Rewire
  `main.dart` home → HomeShell + register providers. Widget test: shell shows
  5 tabs, tapping switches. Test: `test/home_shell_test.dart`.
- [ ] **Task 8: HomeScreen.** greeting + wallet hero + today stats + This Week +
  recent activity (from transactions), RefreshIndicator, loading/empty. Widget
  test renders with a fake provider. Test: `test/home_screen_test.dart`.
- [ ] **Task 9: EarningsScreen + NotificationsScreen.** Earnings (wallet, period
  tabs, breakdown, transactions, settlements); Notifications (All/Unread filter,
  list, mark read, mark-all). Widget tests. Test: `test/earnings_notifications_screen_test.dart`.
- [ ] **Task 10: ProfileScreen + Settings + Help.** Profile (header, stats,
  rows, availability, links, logout w/ unsynced guard), Settings, Help
  (WhatsApp/email/FAQ). Widget tests. Test: `test/profile_screens_test.dart`.
- [ ] **Task 11: Integration pass.** `flutter analyze` clean, full `flutter test`
  green, debug APK build. Fix any gaps.

## Notes

Later phases (own specs): real Scan (QR), COD reconciliation submit, hub pickup
batches, vehicles/documents, detail pages, real push delivery.
