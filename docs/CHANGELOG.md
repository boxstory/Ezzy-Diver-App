# Changelog

Small running log of changes, kept alongside the work. One line per change.
Git history is the full record; this is the quick human-readable view.
Format: `YYYY-MM-DD — scope: what changed` (newest first).

## 2027-01-02
- release: app version is now 1.3.5 (build 9), built with "Continue with Google" switched on.

## 2027-01-01
- feat(login): "Continue with Google" now uses the website's own Google login in the browser, then returns to the app, so
  Google Cloud needs no change. Replaces the version in 1.3.4. Still switched off until the server update is live.
- feat(login): "Continue with Google" for drivers whose account is linked to Google. Built but switched off: it needs the
  server update, this app's key in Google Cloud, and a build with `--dart-define=GOOGLE_LOGIN=true`.
- fix(login): the LinkedIn link opens the right page, and the Google link shows a map pin.
- release: app version is now 1.3.4 (build 8).
- feat(login): the sign-in screen ends with Facebook, Instagram, LinkedIn and Google links, the copyright and the app
  version. Not in the 1.3.2 APK built earlier that day.
- release: app version is now 1.3.3 (build 7).
- feat(login): an eye icon in the password box shows or hides the password.
- feat(login): when a newer version is published, the sign-in screen says so and has an Update button.
- release: app version is now 1.3.2 (build 6).
- feat(ui): the app stays upright (portrait) when the phone is turned sideways.
- chore(deps): screens use the new `material_ui` package instead of the deprecated `flutter/material.dart`; `intl` is now
  0.20. Not in the 1.3.1 APK built earlier that day.
- release: app version is now 1.3.1 (build 5), so the in-app updater can offer it over 1.3.0.

## 2026-12-31
- fix(offline): deliveries not sent yet are no longer deleted when another driver signs in on the same phone. They stay
  stored for the driver who made them, are sent only when that driver signs in there again, and the new driver is told.
- backend(cod): an order the office adds to a hand-in is closed at once, so it cannot be handed in twice. Taking it off
  gives it back to the driver. Needs the server update.
- backend(cod): a refund paid at the door comes off once, not twice, when a rejected hand-in is sent again. Needs the
  server update.
- feat(tasks): parcels to bring back show on Active as one "Failed returns" bubble with the total, how many are still to
  return and how many are overdue. Tap it, or search, to see the full cards and the scan button.
- fix(tasks): the search on Active also filters the parcels under "To Return" (name, seller or number). Area, zone and
  status still leave them in the list.
- fix(profile): profile photo uploads are labelled as images; the server refused every one ("Invalid image file type").
  The button stays hidden until profile editing is turned on.

## 2026-12-30
- fix(brand): the Android app icon shows the whole bag; round icons cut off its bottom edge, and a faint ring is gone.
- backend(contact): the server now has `POST /orders/{id}/contact`, so call attempts are kept as evidence and come back
  on the order. Before, they were lost. No app change; needs the server update and its migration.
- fix(delivery): when the customer paid two ways, Confirm delivery no longer asks for a payment method too; the largest
  part is sent as the main one, as the server does.
- backend(cod): "Collected by method" counts an order paid two ways under both methods (it said "Fawran 0 orders,
  20.00 QAR"). The totals still count it once. Needs the server update.
- release: app version is now 1.3.0 (build 4), so the in-app updater can offer it over 1.2.0.
- ci: GitHub now runs only analyze and the tests; the APK build and download are gone, because the build needs
  `google-services.json`, which is not in git. APKs are built locally. No app change.

## 2026-12-28
- fix(ui): the Payment and Refund boxes on Confirm delivery can be read in dark mode.
- fix(duty): Back no longer closes the app and stops location sharing. It goes to Home first, then to the background.
- fix(tasks): "Retry" on the "No connection" bar can be read in dark mode, and the list tries again every 10 seconds
  while offline (was 45), and when Tasks is opened.
- fix(cod): the settle page says "Waiting for the office" with the amount, not "All COD settled", while handed-in cash
  is unconfirmed. The bar on Home then shows "View" instead of "Submit cash". Needs the backend change below.
- backend(cod): the cash-limit texts no longer count submitted cash as "in hand", and `/driver/cash` sends `submitted`.
- fix(profile): going on duty changes "Offline" to "Available", and going off duty changes it back. On break, on
  delivery and returning are left alone. The office sees the same status.
- fix(ui): help, scan, profile, settings, vehicles, hub and empty-list texts use the theme's colours in dark mode.
- fix(home): the greeting shows the driver's name after an offline start and Retry, not the sign-in name.
- fix(ui): thousands separators on Earnings; Help shows the real app version.

## 2026-12-27
- fix(ui): a long note or reference on the settlement page wraps instead of running off the right edge.
- fix(ui): the text on the transaction and settlement pages, and the help text on the COD tab, can be read in dark mode;
  it used fixed dark greys instead of the theme's colours.
- fix(cod): the "to settle" badge on Home and the COD tab counts only orders with cash to hand in, not orders paid fully
  by Fawran or card. An older server without the cash list keeps its own count.

## 2026-12-26
- test(duty): fixed 15 tests that still opened delivery details off duty, which the duty gate blocks on
  purpose; they now go on duty first. Tests only, no app change.

## 2026-12-25
- backend(cod): Edit COD shows an existing split and replaces it only after staff confirm; before, it reported success
  and kept the split. Also: a database default for `cod_link_after` (migration `fleet/0083`), bulk hand-in takes the same
  methods as a single one, and a hand-in emptied by staff is worded correctly (backend repo, commits `5abb9ab2`,
  `d5f583e4`, `d0b0fccb`, `56e0717a`, `59f599d1`).
- fix(cod): the COD tab reloads after a hand-in and shows payment link money; the delivery dialog offers a reference
  field when part of a split is electronic; the PDF slip says how the money was handed in and that it is final only
  after the office checks it (commit `2057ccb`).
- feat(cod): a COD hand-in opens as one statement on the transaction page: cash orders, electronic payments with
  references, adjustment and total. "Share slip" there and on Settle COD makes a PDF without customer names or phones
  (new packages `pdf` and `printing`). Settle COD asks before a saved split is removed and no longer says "All COD
  settled" while cash or a door refund is open (commits `957f677`, `3a54218`). Not tried on a device yet.
- backend(cod): when the office adds or removes an order on a hand-in, only the cash part is counted, and a refund booked
  after the hand-in no longer lowers it (backend repo, commits `f7ef1b0f`, `8c923985`).
- feat(cod): the delivery dialog offers only Cash and Fawran, also when the customer pays two ways; an entry already
  saved as Card keeps its value, and payment link is ready but hidden (commit `750a6ef`).
- feat(cod): the Settle COD screen shows the cash to hand in and the electronic payments together, can split one
  order into cash and Fawran, and can confirm electronic payments when no cash is held (commits `f17f7b9`,
  `df76aa1`, `d8de587`). Card, payment link and ATM cannot be chosen yet. Not tried on a device yet.
- backend(cod): a transaction's detail now carries a statement for a COD hand-in: cash orders, electronic
  payments, adjustment and total (backend repo, commit `f67f9033`). Not in the app yet.
- backend(cod): the pending COD list says which jobs still need handing in and which door refunds the next
  hand-in takes off (backend repo, commit `726fc26c`).
- feat(cod): the app can read and send the cash and electronic parts of a COD hand-in (models and API services;
  commits `5fd99fd` to `b3dd672`). The screens do not use it yet.
- backend(cod): the office Cash Ledger and Collect COD lists show the Fawran, link and card money each hand-in
  closed, and rejecting a 0.00 hand-in is worded correctly (backend repo, commits `492481f4`, `befeca85`).
- backend(cod): hand-in replies give the cash really deposited and the Fawran, link and card totals; a driver
  with no cash can confirm electronic payments with a 0.00 hand-in (backend repo, commits `0a6f44e3`,
  `74bc87cd`). Not in the app yet.
- backend(cod): a single COD hand-in can say which part was cash and which was electronic; only the cash is
  deposited and the change goes on the order history (backend repo, up to commit `7fde8d1c`). Not in the app yet.
- backend(cod): the pending COD list (`driver/cod/pending/`) now gives each job's cash part and lists
  every Fawran, link and card payment since the last hand-in, with totals (backend repo, commits `618c8a34`,
  `306485e9`). The app does not show them yet.
- backend(cod): payment link recognised across books, driver API, partial delivery and office pages
  (backend repo, commit `18697d88`; needs migration `delivery/0064`). Drivers cannot pick it yet.
- fix(auth): signing out (idle, manual or a session the server rejects) now closes every open page,
  sheet and dialog, so customer details no longer stay on screen over the login page.
  `lib/screens/home_shell.dart`, `test/idle_logout_test.dart`.
- fix(auth): the 30-minute idle logout now counts touches anywhere in the app, including pages, sheets
  and dialogs opened over the tabs; before, a driver using one of those could be signed out mid-use.
  The 30 minutes is unchanged. `lib/screens/home_shell.dart`, `test/idle_logout_test.dart`.
- backend(cod): added the `link` (Payment link) electronic payment method, accepted at door close-out
  and never counted as driver cash on the task (backend repo, commit `6945c7d0`).
- backend(cod): the running COD ledger now keeps payment-link money on its own balance (`cod_link_after`)
  instead of booking it as cash or losing it in a split (backend repo, commit `d322324b`, migration 0083).
- brand(icon): app launcher icon rebuilt from `ezzygo_logo_2027.png` as a proper Android adaptive
  icon so the round/circle icon fills edge-to-edge with brand yellow (`#F9DC0B`) — no more white
  space around the circle. Added `mipmap-anydpi-v26/ic_launcher.xml` + `ic_launcher_round.xml`
  (solid-yellow background layer + bag-logo foreground layer), `ic_launcher_foreground.png` and
  full-bleed `ic_launcher.png` / new `ic_launcher_round.png` for all densities, the
  `ic_launcher_background` colour resource, and `android:roundIcon` in the manifest. Native change —
  needs a full rebuild/reinstall to show.
- brand(logo): in-app logo (`assets/images/ezzygo_logo.png`, shown on login/splash/tasks via the
  `EzzyLogo` widget) was the old art with **opaque white corners**, so on the navy login/splash
  background it rendered as a white box around the yellow circle. Replaced it with the new
  transparent-corner logo from `ezzygo_logo_2027.png`, so only the yellow circle shows and blends
  into the background.
- brand(icon): regenerated the **iOS** app icon set (opaque, full-bleed brand yellow + bag, for
  iOS's own rounded mask) and the **web** favicon / PWA icons (transparent for standard, full-bleed
  yellow for maskable) from the same new logo so every surface matches.
- brand(splash): fixed the Android 12+ cold-start splash cropping the logo. Android 12 (API 31+)
  shows its own system splash using the app icon and only displays the inner ~2/3 of an adaptive
  icon, which clipped the bag. Added `values-v31/styles.xml` overriding `LaunchTheme` with
  `windowSplashScreenBackground` = navy `#001F3F` (matching the Flutter `EzzySplash`) and
  `windowSplashScreenAnimatedIcon` = new `@drawable/splash_icon` (logo sized to the splash safe
  zone, all densities). Pre-31 keeps the existing `launch_background`.
- fix(duty): Hub pickups is now locked off duty. Previously the Hub pickups flow (opened from Home) and
  its Accept/advance-batch actions were not duty-gated, so an off-duty driver could still open it and
  progress a batch — inconsistent with "deliveries are locked". The Home "Hub pickups" tap now runs
  `requireOnDuty` (shows the "Go on duty" prompt instead of opening), and `_accept` / `_advance` in the
  batch detail are gated too (covers going off duty while already inside). `lib/screens/home_screen.dart`,
  `lib/screens/hub_batch_detail_screen.dart`.
- ui(duty): dark-mode contrast fix for the persistent off-duty banner (Home/COD). The banner body text
  was hard-coded navy, which is near-invisible on the dark scaffold; it now uses the theme's strong text
  colour (`context.ez.textStrong` — navy in light, near-white in dark), the red tint is lifted
  (0.12 → 0.22 alpha in dark mode only), and the "Go on duty" action is an explicit bold red. Light mode
  is unchanged. `lib/screens/home_shell.dart` (`_OffDutyBanner`).
- ui(duty): off-duty now reads in red, and the tap-triggered "Go on duty" popup stands out. The whole
  Profile duty card is highlighted while off duty — red-tinted background, red border, and a solid red
  icon chip with a white icon — instead of the old passive grey; on duty it stays a normal surface card. `showTopNotice`
  gained a `highlight` + optional leading `icon`: the "Go on duty to …" notices (`requireOnDuty` in
  `lib/widgets/task_widgets.dart`, and delivery-detail in `lib/widgets/task_detail_sheet.dart`) now show a
  light red-tinted callout with a visible gps-off icon, strong navy text and a red action — matching the
  persistent off-duty banner. `lib/screens/profile_screen.dart`, `lib/widgets/top_notice.dart`.
- ui(duty): stronger off-duty gate. While off duty, the Tasks and Scan tabs now show a full-screen
  "You're off duty — Go on duty" wall instead of their content; Home and COD stay usable (keeping the
  thin banner) and Profile stays clean (the duty switch is there). Delivery-detail popups
  (`showTaskDetail`) are suppressed off duty with a "Go on duty to open delivery details" notice. The
  gate/banner's button jumps to Profile. `lib/screens/home_shell.dart`, `lib/widgets/task_detail_sheet.dart`;
  tests in `test/off_duty_gate_test.dart` (+ `home_shell_test.dart` now runs on duty).
- brand: renamed "EZZY Delivery" → "EZZYGO Delivery" and added the new logo/app icon. New brand art
  `assets/images/ezzygo_logo.png` (yellow circle + shopping-bag wordmark) wired into `EzzyLogo`
  (was a placeholder "E"); regenerated all Android mipmap, iOS AppIcon, and web/favicon icons from it.
  Display name updated in `AndroidManifest.xml` (`android:label`), iOS `Info.plist` (`CFBundleDisplayName`),
  `web/manifest.json`, `web/index.html`, and all in-app strings (splash, login, home, profile, help, about,
  scan, tasks, on-duty notification). Package id `com.ezzydelivery.driver`, the Dart package name
  `ezzy_delivery`, and `ezzydelivery.qa` backend URLs were deliberately left unchanged (signing / updater /
  live API identity).
- security(dev): `FLAG_SECURE` gated to release builds only. Debug builds no longer set the
  secure-window flag, so the app can be screenshotted / screen-driven during development;
  release builds (non-debuggable) still apply it, so production stays protected. See
  `android/app/src/main/kotlin/com/ezzydelivery/driver/MainActivity.kt`. Pre-production to-do
  to re-verify / un-gate is tracked in `docs/FLUTTER_TODO.md` ("Pre-production checklist").

## 2026-12-24
- build: release signing. `android/app/build.gradle.kts` now reads `android/key.properties`
  (git-ignored) and signs release builds with a real keystore (`android/app/ezzy-release-key.jks`,
  alias `ezzy-release`), falling back to debug keys when that file is absent (fresh clone / CI). A
  committed `android/key.properties.example` documents the format. This gives the in-app updater a
  stable signing identity so updates install over previous builds. Also: `lint { checkReleaseBuilds
  = false }` added to work around an Android-lint crash under JDK 17 (`List.removeLast()` is JDK 21+).
- updates: in-app APK updater for sideloaded builds. Settings → App → "Check for updates" queries the
  public GitHub repo's latest release (`boxstory/Ezzy-Diver-App`), compares its tag against the running
  version, and — if newer — downloads the attached `.apk` and launches the Android system installer via the
  `ota_update` plugin (progress dialog, release notes, retry on failure). Needs the
  `REQUEST_INSTALL_PACKAGES` permission (added) and the one-time "install unknown apps" allowance; the plugin
  supplies its own FileProvider. Each release tag must attach the built `app-release.apk`. GitHub check +
  semver compare live in `lib/services/update_service.dart` (unit-tested); download/install UI in
  `lib/widgets/update_dialog.dart`. Release APKs stay HTTPS-only.

## 2026-12-23
- ui: This Week rating uses a gold Material star icon instead of the ⭐ emoji.
- contact: call-log contact proof (Android only). After the driver taps Call, the app reads the
  outgoing cellular call log and reports attempt times and call durations to
  `POST orders/<id>/contact` as dispute/SLA evidence. Informational only: it does not change
  task status. Permission: the `call_log` plugin makes the app request the Android **Phone**
  permission group (READ_CALL_LOG, WRITE_CALL_LOG, READ_PHONE_STATE, READ_PHONE_NUMBERS), not
  just call-log read. Reporting is best-effort (sent once, not queued or retried); the backend request is in
  `docs/BACKEND_CHANGES.md` (2.10).
- sending: when the phone's secure store does not answer, unsent deliveries already in it are no longer overwritten; it
  is tried again, and the driver is told to keep the app open if a change could not be stored.
- session: a lost refresh response (timeout / dropped connection) is now retried with the SAME refresh token
  — the backend honours it for 60s — instead of signing the driver out on a momentary blip; a refresh the
  server actually answers with an error is still final.
- session: the server's own 401 message now reaches the sign-in screen verbatim, so a switched-off account
  sees "Your account can no longer use the app. Contact operations." (was always the generic "session has
  expired"); a disabled account no longer triggers a pointless refresh before signing out.
- security: customer data hardened against leaking off a driver's phone — (1) the order cache and offline queue (names,
  addresses, phones, delivery codes) are now stored encrypted at rest via the OS keystore instead of plain
  SharedPreferences, migrating and scrubbing any old plaintext on first run; (2) Android backup disabled
  (`allowBackup=false` + data-extraction rules) so that data can't be pulled via adb/cloud backup or device transfer;
  (3) FLAG_SECURE blocks screenshots, screen recording and the recent-apps thumbnail; (4) auto sign-out after 30 min of
  foreground inactivity (paused while backgrounded so a navigating driver isn't logged out; queued work is kept, not wiped).
- duty gate: status updates (Start pickup, Delivered, Failed, Postpone, Accept/Take job, Hand-in) and the customer
  Call / WhatsApp buttons on the task card and detail sheet are now blocked while off duty — tapping shows a "Go on duty to
  …" prompt with a one-tap button. Address edits and COD settlement are unaffected.
- duty switch: moved from the Tasks app bar to the Profile page (one place to go on/off duty).
- duty banner: off duty, every tab except Profile shows an "off duty — deliveries are locked" banner with a "Go on duty"
  button that jumps to Profile.
- notices: the "new task" alert and the "update failed" message now use the branded navy banner instead of a plain grey snackbar. The incoming-task alert stays at the bottom for 8s (banner gained optional bottom placement + duration); the update-failed notice uses the default top banner.
- sending: a broken secure connection (a Wi-Fi login page, for example) keeps an unsent delivery instead of dropping it.

## 2026-12-22
- ui: review fixes — finish QAR sweep (earnings breakdown tiles), mirror the wallet gold glow
  under RTL (`PositionedDirectional`), glow color via `EzzyColors.gold`; +RTL/large-text tests.
- ui: count-up animation on the wallet hero figures on load (reduce-motion aware).
- ui: `PressableScale` press cue (scale + haptic, reduce-motion aware); light status-bar icons
  on the navy splash/login via `AnnotatedRegion`.
- ui: branded splash (EzzySplash) replaces the cold-start spinner; login gets a navy backdrop,
  token-based error color (dark-mode safe) and a submit haptic.
- release builds use https://ezzydelivery.qa/api/v1/ by default (was a placeholder address).
- robustness pass (no behaviour change, fewer crashes): the on-duty switch can no longer crash if the phone is mid
  permission-prompt — a GPS error just leaves the switch off; tapping Call / WhatsApp / Maps / Waze / the profile phone
  number never crashes when no app can open it; correcting a drop-off location (and AI-parse confirm) can't crash if the
  order was just removed by a refresh or logout.
- robustness: the app no longer crashes on launch when the saved sign-in is corrupt or the secure store is locked — it
  starts signed-out; startup never hangs on the splash if restoring the session fails.
- robustness: one broken saved change no longer kills all offline syncing, and a change that can never be sent is
  dropped (and reported) instead of retried for ever and blocking that order's later changes.
- robustness: one bad order record from the server no longer blanks the whole orders list; hand-in, open jobs,
  settlements, transactions, hub batches and the daily report tolerate an empty or unexpected server reply.
- robustness: profile-photo and document camera/gallery failures now show a message instead of doing nothing; Logout
  always completes even if a teardown step fails.
- money: a blank server amount shows "0" instead of a bare " QAR".
- order card: Delivered and Failed on an order that is on the road. Failed asks to call the customer first.
- delivery photo: recovered when Android closed the app while the camera was open.
- home: a bar for a document that expired or will within 30 days.
- sending: photos wait in a safe folder until sent; a refused change goes back to the server's version; one order the
  server cannot save no longer holds up the others; "saved" is only said for changes that really are queued.
- delivery: a refused delivery reopens filled in; asks when the amount differs from what is due, and before closing a
  started one; a refund must be marked paid. Failed: details only needed for "Other". Postpone starts at tomorrow.
- start: warns when off duty, with a button to go on duty. Messages show above an open order sheet.
- scan: every matching order is listed instead of only the first. Tasks: a bar shows when there is no connection.
- settlement: shows the selected cash and asks before submitting; no double hand-in after a lost answer; the COD page
  lists only cash still held. Hub steps ask first.
- report: opens at once, Today/Yesterday, Copy. Documents: camera, date picker, real error text.
- sign-in: a new driver on the phone no longer sees the last driver's name, money or orders; Logout asks first.
- network: a page that loads over a dropped connection is tried once more before showing "Could not load".
- home: the real name is loaded on start, not only after opening Profile.
- home: the title and the "This Week" figures fit on a small phone.
- task details: a delivered or failed order no longer says "Collect" in the items row.
- failed delivery: the Reason box no longer overflows on a phone; Details is marked as required; both this and
  Postpone show the order number.
- maps: an order without a real pin (0,0) opens Maps by its address, and Waze is hidden; it went to the sea off Africa.
- hub pickups: show the shop to collect from and the hub to bring it to (only the hub was shown, as "Pickup");
  no "0.00 QAR" on orders with nothing to collect.
- home: greet the driver by his real first name, like the PWA.
- earnings: cash handed to the office shows as going out (-) and is no longer green like an earning;
  the list is called Transactions.
- tasks: finished orders show their COD, not "Collect".
- home: after all cash is submitted the bar says to ask the office to confirm it.
- tasks: Hand in on parcels to bring back (button or label scan); they wait as "Handed in" until staff scan them.
- backend(driver_api): `POST driver/returns/<task>/hand-in` moves the parcel to the existing `in_manifest` state;
  the driver stays responsible for it until staff receive it.
- cod: Settle COD lists only the cash to hand in for each order; it showed the card part as well.
- backend(driver_api): `driver/cash` also sends that cash per order as `handin`.
- home: the PWA's bars for the cash limit (Submit cash) and parcels to bring back (See parcels).
- backend(driver_api): `driver/cash` also sends those bars as `notices`, from the same rules as the PWA.
- location: a parked on-duty driver sends a fresh position about every 4 minutes, so the office map no longer
  calls him stale while he waits.
- push: "New order assigned" alert with sound when the office assigns an order, also with the app closed;
  a message with a View button when it is open. No customer details in the alert.
- backend(driver_api): send that alert from `push.py` / `signals.py`; not for jobs a driver takes himself.
- deps: geolocator 13 -> 14.0.2 with the fixed Android part. The old Android plugin could freeze the app when GPS stopped
  (flutter-geolocator #1795); seen here when going off duty.
- location: on Android an on-duty driver keeps sharing while in Google Maps or Waze, behind a permanent
  notification; off duty, logout or closing the app stops it.
- tasks: match the PWA. Cards show order number, seller, pickup-to-drop-off route, zone and area names,
  pin accuracy, paid/collect, items, earnings and notes; tabs are New, Assigned (with Accept), Active and
  History; area/zone/status/sort filters and search. The daily report moved to the app bar.
- scan: labels carry the order number, which the scanner now matches (it compared the task number only);
  New and Assigned get the PWA's scan buttons, and a scanned open job can be taken from its card.
- tasks: Accept / Start / Delivered / Failed stay pinned at the bottom of the details sheet.
- backend(driver_api): orders carry a read-only `card` block with those facts (`contract.py`).
- ui: gold wallet glow + top hairline (sparing brand accent); drop the emoji from the greeting.
- ui: tabular `MoneyText` for amounts (wallet hero) + currency label unified to QAR app-wide.
- theme: bundled Inter font + semantic `TextTheme` scale (tabular figures on number styles);
  greeting/stat/name/card-title styles now read theme tokens.
- orders: hide Edit Loc and AI Parse on delivered and failed orders (the server refuses the change).
- docs(plan): add premium UI/UX polish plan (font+type scale, tabular money, gold accent,
  branded login/splash, haptics/chrome, count-up) — `docs/superpowers/plans/2026-12-22-premium-ui-polish.md`.
- api: add `HybridApiService` - orders use the Bearer orders API, wallet/profile stay on the
  Token API; one sign-in opens both. Postpone, edit location, parse and daily report now connect.
- orders: request jobs up to 60 days ahead; offline changes saved under old numeric ids still send.
- profile: hide vehicle and photo editing (no backend route).
- home/earnings: count finished jobs only, like the PWA; orders: history now covers 30 days.
- tasks: New tab lists open jobs to take; parcels to return show above Assigned.
- cod: collections split by cash, Fawran, card and prepaid.
- backend(driver_api): read-only `driver/jobs`, `driver/returns`, `driver/cash` (`views_work.py`).
- home/cod: figures reload when the tab is opened.
- vscode: run config for the emulator; use the Flutter in C:\dev\flutter (3.38.3 cannot build this project).
- backend(driver_api): treat `customer_confiration_pending` (stored spelling) as in progress.
- docs: add this CHANGELOG, updated at the same time as each change.
- android(debug): add `network_security_config.xml` allowing cleartext to localhost,
  127.0.0.1, 10.0.2.2, and LAN/Tailscale IPs (192.168.18.20, 100.70.67.40) for local testing.
- android(debug): reference the network security config from the debug `AndroidManifest.xml`.
- backend(env): extend `ALLOWED_HOSTS` with emulator/LAN/Tailscale hosts for real-device testing
  (requires a `runserver` restart to take effect).
- verified: emulator login works end-to-end (emulator → `adb reverse` → `localhost:8000`
  → Django auth → dashboard); stuck-loading was the stale `com.ezzy.ezzy_delivery` build.

<!-- Add new entries above this line, newest date first. -->
