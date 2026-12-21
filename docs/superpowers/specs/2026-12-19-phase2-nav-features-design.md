# Phase 2 — Nav Shell + Earnings, Notifications, Profile (Design)

**Status:** design for review
**Spec date:** 2026-12-19
**Builds on:** Phase 1 (`EzzyApiService` Django REST adapter, Token auth, COD delivery). Merged into `complete-app`.

## Goal

Bring the native Flutter app toward **parity with the driver PWA** by porting
its screens: grow the single-home app into a four-tab native shell and add three
feature areas — **Earnings**, **Notifications**, **Profile** (+ Settings & Help)
— each backed by its own provider and new `ApiService` methods, wired to the
real Django `/api/v1/driver/...` endpoints, with mock mode preserved.

**Fidelity (user decision): native adaptation.** Match the PWA's structure,
content, colors and branding, but rebuild with native Flutter/Material patterns
(real bottom nav, native lists, pull-to-refresh). On-brand and familiar, but a
proper native app — cleaner and more maintainable than a WebView port.

### Visual reference — the PWA templates

The driver PWA lives as Django templates (the port's source of truth for layout
and branding):
`ezzydelivery/fleet/templates/fleet/driver_{tasks,earnings,notifications,profile,settings,help}_pwa.html`.
Each Phase 2 screen mirrors its PWA counterpart's sections, order, labels, icons
and colors, adapted to native widgets.

## Architecture (per user decisions)

- **Nav shell (PWA-faithful, 5 tabs):** `BottomNavigationBar` + `IndexedStack`,
  tabs **Home / Tasks / Scan / COD / Profile** (default: Home). `IndexedStack`
  keeps each tab's state alive. A shared **header bell** (unread badge) opens
  the Notifications screen; the Profile "My Earnings" row opens the Earnings
  screen — i.e. Earnings and Notifications are *pushed pages*, not tabs, exactly
  as in the PWA. **Scan** and **COD** are placeholder tabs ("coming soon") until
  their later phases; their quick-action entry points route to the placeholders.
- **State:** one `ChangeNotifier` per feature — `HomeProvider`,
  `EarningsProvider`, `NotificationsProvider`, `ProfileProvider` — each mirroring
  `AuthProvider`: `isLoading` / `error` fields and a `load()` that does
  try → `ApiException` → finally `notifyListeners()`. Registered in `main.dart`.
  (`HomeProvider` was added because the PWA-faithful nav makes Home a real
  landing tab; it reuses the earnings endpoints plus recent transactions.)
- **API:** new abstract methods on `ApiService`, implemented in **all** concrete
  classes so the app compiles: `MockApiService` (demo data), `RestApiService`
  (dormant generic adapter — minimal generic impls), `EzzyApiService` (live
  Django adapter — real endpoints).
- **Theme:** re-skin the whole app to the PWA's **navy** palette (see Theme
  section). This replaces the current yellow theme and restyles the existing
  login + tasks screens too.
- **Shared widgets:** port the PWA's card primitives as reusable Flutter widgets
  (`FleetCard`, `FleetStatTile`, `FleetBadge`, `FleetListItem`, `FleetWalletCard`,
  `FleetEmpty`) so every screen is consistent and the port is DRY.
- **Models:** `DriverProfile`, `Transaction`, `Settlement`, `DriverStats`,
  `AppNotification`.
- **Screens:** each data screen = provider + `RefreshIndicator` over a scroll
  view; loading / error / empty states like the existing dashboard.

### Where the current dashboard goes

Today's `DashboardScreen` is really the **Tasks** experience: an internal
Assigned / Completed / Report switch, the on-duty location `Switch`, the
pending-sync chip, and the account/logout menu. In Phase 2 its body becomes a
`TasksScreen` widget mounted as the **Tasks** tab. The on-duty switch and sync
chip stay on the Tasks app bar (they belong to task work). The account/logout
menu moves to the **Profile** tab. `main.dart`'s `home:` becomes the new
`HomeShell`, which defaults to the **Home** tab.

## Theme (navy re-skin)

Replace `lib/theme.dart`'s yellow scheme with the PWA tokens:
- **Primary / dark / navy:** `#001f3f` (primary), `#001233` (dark), `#0a2540`
  (navy, for gradients). **Gold accent:** `#f7c000` (used sparingly — wallet
  glow / highlights). Brand string stays "EZZY Delivery" (display) / the PWA
  uses "EzzyDelivery".
- **Semantic:** success `#10b981` (light `#d1fae5`), warning `#f59e0b` (light
  `#fef3c7`), danger `#ef4444` (light `#fee2e2`), info `#3b82f6` (light
  `#dbeafe`).
- **Neutrals:** scaffold bg `#f8fafc`, card white, border `#e5e7eb`, grey scale
  `#6b7280`/`#9ca3af`/`#374151`. **Radii:** sm 8 / md 12 / lg 16 / full 999.
- `ColorScheme.fromSeed(seedColor: navy, primary: navy, onPrimary: white)`;
  app bar white w/ navy foreground; filled buttons navy-on-white. Expose the
  palette as `const` colors (`EzzyColors`) for the fleet widgets.

## Decisions / rulings

1. **Money is a display string.** Every monetary field is serialized by the
   backend as a string (`str(Decimal)`), e.g. `"120.00"`. Models store these
   verbatim as `String` for display — no float parsing — so no precision is
   lost and QAR fractional amounts render exactly. Numeric non-money fields
   (`success_rate`, `wallet_usage_pct`, ratings, counts) are parsed to
   `double`/`int`.
2. **No pagination.** All list endpoints return the full filtered set
   (notifications capped server-side at 100). Providers hold the whole list;
   no cursor plumbing.
3. **"Notifications" = in-app list + mark-read, opened from the header bell.**
   The server stores a push token (`Driver.driver_meta`) but has **no**
   FCM/APNs/OneSignal send path (confirmed by codebase search). So Phase 2 ships
   the fully-wired in-app `DriverNotification` feed (unread badge on the bell,
   mark-read) reached from the shared header bell, as in the PWA; device-token
   registration already exists from Phase 1. Real push *delivery* is a backend
   project, deferred.
4. **RestApiService stays and is extended.** It implements `ApiService`, so it
   must gain the new methods or the app won't compile. It is dormant (not in
   the widget tree), so its new methods get minimal generic implementations
   (conventional REST paths, same models). The live path is `EzzyApiService`.
5. **Driver availability** (`offline/available/on_delivery/on_break/returning`)
   is a backend concept distinct from the app's on-duty location switch. Profile
   shows and can set availability via `driver/status/`. The on-duty switch
   (location sharing) is unchanged.
6. **Scope:** this phase is the navy re-skin + the 5-tab shell + **Home**,
   **Tasks** (port), **Profile**, **Settings**, **Help**, plus the **Earnings**
   and **Notifications** pushed pages. **Scan** and **COD** tabs are placeholders.
   COD reconciliation submit (`cod/pending`, `cod/submit`), hub pickup batches,
   vehicles/documents management, and real push *delivery* are later phases.
   Home surfaces `pending_cod_count` and wallet COD-in-hand as hints only.
7. **Home data is best-effort from available endpoints.** The PWA Home is
   server-composed (task-count breakdown, weekly stats, an activity timeline,
   document alerts). The app has `dashboard/` (wallet + today stats + counts),
   `performance-metrics/?period=week` (weekly), and `transactions/` (recent
   activity). Home renders greeting + wallet + today stats + week performance +
   a recent-activity list built from recent transactions. The document-alerts
   card is deferred to the documents phase.

## Backend contracts (as mapped; all Token-auth, errors `{"error": "..."}`)

### Earnings
- `GET driver/dashboard/` → `{driver{...}, wallet{cod_in_hand, credit_limit,
  available_credit, pending_earnings (str), wallet_usage_pct (float),
  is_wallet_warning, is_wallet_blocked (bool)}, today_stats{total, completed,
  in_progress, pending (int)}, active_task (null|{...}), pending_cod_count (int),
  unread_notifications (int)}`.
- `GET driver/performance-metrics/?period=week|month|all` → `{period,
  total_deliveries, completed_deliveries, failed_deliveries (int),
  success_rate (float), customer_rating, rating_count,
  earnings_this_period, pending_earnings, pending_settlement_amount,
  total_lifetime_earnings (str)}`.
- `GET driver/transactions/?type=&start_date=&end_date=` → `{count, transactions:[
  {transaction_code, transaction_type, transaction_type_display, amount (str),
  description, payment_method, reference_number, task_id (int|null),
  task_number (str|null), settlement_code (str|null), cod_in_hand_after,
  wallet_balance_after, pending_earnings_after (str), created_at (ISO)}]}`.
- `GET driver/settlements/?status=` → `{count, settlements:[{settlement_code,
  status, status_display, period_start, period_end (date), total_deliveries (int),
  gross_earnings, deductions, bonuses, net_amount (str), payment_method,
  payment_reference, created_at, approved_at (ISO|null), paid_at (ISO|null)}]}`.

### Notifications
- `GET driver/notifications/?unread=1` → `{unread_count (int), notifications:[
  {id (int), title, message, notification_type, related_task_id (int|null),
  is_read (bool), created_at (ISO), read_at (ISO|null)}]}`.
- `POST driver/notifications/mark-read/` body `{ids:[int]}` (omit → mark all)
  → `{success:true, marked_read (int)}`.

### Profile
- `GET driver/profile/` → `DriverSerializer`: `{driver_id, driver_code,
  driver_phone, driver_whatsapp, driver_bio, driver_languages,
  driver_license_number, driver_rating (num), driver_rating_count (int),
  driver_status, driver_availability, created_at, updated_at,
  profile{first_name, last_name, email, ...}, driver_vehicle:[...],
  driver_document:[...]}`.
- `POST driver/status/` body `{availability}` (one of offline/available/
  on_delivery/on_break/returning) → `{success:true, availability,
  availability_display}`.

## New ApiService methods

```dart
Future<DriverStats>       getEarningsSummary({String period = 'month'});
Future<List<Transaction>> getTransactions({String? type, DateTime? from, DateTime? to});
Future<List<Settlement>>  getSettlements({String? status});
Future<NotificationsPage> getNotifications({bool unreadOnly = false});
Future<int>               markNotificationsRead({List<int>? ids}); // returns marked_read
Future<DriverProfile>     getProfile();
Future<DriverProfile>     setAvailability(String availability);    // returns refreshed-ish profile
```

- `getEarningsSummary` (EzzyApiService) calls **both** `dashboard/` and
  `performance-metrics/` and merges them into one `DriverStats`.
- `NotificationsPage` is a tiny holder `{List<AppNotification> items; int unreadCount}`.
- `setAvailability` posts `driver/status/`; since that response is thin, the
  adapter re-reads `driver/profile/` so the provider always holds a full profile.

## Models (field → source)

- **DriverStats** (Earnings view-model, composed from dashboard + performance):
  `codInHand, availableCredit, pendingEarnings, walletUsagePct (double),
  isWalletWarning, isWalletBlocked (bool), todayTotal/Completed/InProgress/Pending
  (int), pendingCodCount, unreadNotifications (int)` from dashboard;
  `period, totalDeliveries, completedDeliveries, failedDeliveries (int),
  successRate (double), earningsThisPeriod, pendingSettlementAmount,
  totalLifetimeEarnings (str)` from performance. Two factories:
  `DriverStats.fromDashboard(json)` and `withPerformance(json)` merge.
- **Transaction:** `code, type, typeDisplay, amount, description, paymentMethod,
  referenceNumber, taskId (int?), taskNumber (String?), settlementCode (String?),
  codInHandAfter, walletBalanceAfter, pendingEarningsAfter, createdAt (DateTime?)`.
- **Settlement:** `code, status, statusDisplay, periodStart, periodEnd (DateTime?),
  totalDeliveries (int), grossEarnings, deductions, bonuses, netAmount,
  paymentMethod, paymentReference, createdAt, approvedAt, paidAt (DateTime?)`.
- **AppNotification:** `id (int), title, message, type, relatedTaskId (int?),
  isRead (bool), createdAt (DateTime?), readAt (DateTime?)`.
- **DriverProfile:** `id, code, phone, whatsapp, bio, languages, licenseNumber,
  rating (double), ratingCount (int), status, availability, name (first+last),
  email, vehicles (List<String> display labels), documents
  (List<DriverDocumentRef{type, status, expiry}>)`. Full document management is
  a later phase; Phase 2 shows a summary only.

## Screens

- **HomeShell:** `Scaffold` with a shared app bar (logo + title + **bell** with
  unread badge + refresh) and `IndexedStack(children:[HomeScreen, TasksScreen,
  ScanPlaceholder, CodPlaceholder, ProfileScreen])` + `BottomNavigationBar`
  (Home / Tasks / Scan / COD / Profile, per-tab active colors from the PWA:
  blue/green/violet/amber/sky). The bell routes to `NotificationsScreen`.
- **HomeScreen:** `RefreshIndicator` → greeting (time-of-day + first name +
  avatar), wallet hero (COD in-hand | wallet available, navy gradient + gold
  glow), quick-action chips (Scan / Tasks / COD / — route to tabs/placeholders),
  today stats (deliveries / pending / COD), "This Week" card (deliveries /
  success % / rating) + weekly-goal progress, recent-activity list (from recent
  transactions). `HomeProvider.load()`.
- **TasksScreen:** the current dashboard body, extracted (behavior preserved:
  sub-tabs, on-duty switch, sync chip, auto-refresh, lifecycle), re-skinned navy.
- **ScanPlaceholder / CodPlaceholder:** centered `FleetEmpty` "Coming soon" with
  the tab's icon; wired so later phases drop in the real screen.
- **EarningsScreen** (pushed from Profile): `RefreshIndicator` → wallet card
  (COD in hand, pending earnings, available credit, usage %, warning/blocked
  banner), period tabs (Week/Month/All), earnings breakdown tiles, transactions
  list, settlements list. `EarningsProvider.load(period)`.
- **NotificationsScreen** (pushed from the bell): `RefreshIndicator` → All/Unread
  filter chips, list of `AppNotification` (unread tinted/bold), per-item tap
  marks read, "Mark all read" action, empty state. `NotificationsProvider`.
- **ProfileScreen:** navy-gradient header (avatar, name, status + rating badges),
  stats overview (deliveries / earnings), quick-actions + account-info rows,
  availability selector (`setAvailability`), links to **Earnings**, **Settings**,
  **Help**, and **Logout** (moved from the old app bar, with the existing
  unsynced-changes guard). App version footer. `ProfileProvider`.
- **SettingsScreen:** availability status selector (duplicated entry point),
  account rows (edit profile / change password — external links), app version +
  driver id, Help + Logout. Extends existing `info_screens.dart`.
- **HelpScreen:** contact support (WhatsApp `wa.me/97430001000`, email
  `support@ezzydelivery.qa`), FAQ accordions, quick links, version footer.

## Error / empty / offline behavior

Each provider mirrors the orders flow: first load shows a spinner; an
`ApiException` with no cached data shows the message + Retry; a populated screen
keeps stale data and surfaces refresh errors via `RefreshIndicator`/snackbar.
A 401 anywhere routes through the existing `onUnauthorized` → forced re-login.

## Testing

- **Model tests:** `fromJson` for each model incl. string-money passthrough,
  null-safe missing fields, ISO date parsing, DriverStats dashboard+performance
  merge.
- **Adapter tests** (`EzzyApiService`, MockClient): each method hits the right
  path/verb, sends Token header, parses the documented shape;
  `getEarningsSummary` issues both GETs and merges; `markNotificationsRead`
  with/without ids; `setAvailability` posts then re-reads profile.
- **Provider tests:** `load()` sets isLoading→populates→clears; `ApiException`
  populates `error`; mark-read updates unread count.
- **Mock tests:** mock methods return non-empty demo data so demo mode renders.
- Full suite stays green; `flutter analyze` clean.

## Out of scope (later phases)

Real **Scan** and **COD** screens (placeholders this phase), COD reconciliation
submit, hub pickup batches, real push *delivery* (needs server FCM), vehicles &
full document management, transaction/settlement **detail** pages, avatar upload,
tasks-map / turn-by-turn navigation, live smoke test (needs USB phone + backend).

## Execution note

This is a large phase (navy re-skin + shared widgets + 5 screens + 2 pushed
pages + 2 placeholders + 4 providers + 5 models + 7 API methods). The plan will
draw task boundaries so it can run inline or subagent-driven; splitting
execution into 2A (theme + shell + Home + Tasks + Profile/Settings/Help) and 2B
(Earnings + Notifications) is an option at the handoff.
