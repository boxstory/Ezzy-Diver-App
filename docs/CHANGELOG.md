# Changelog

Small running log of changes, kept alongside the work. One line per change.
Git history is the full record; this is the quick human-readable view.
Format: `YYYY-MM-DD — scope: what changed` (newest first).

## 2026-12-23
- ui: This Week rating uses a gold Material star icon instead of the ⭐ emoji.
- contact: call-log contact proof (Android only). After the driver taps Call, the app reads the
  outgoing cellular call log and reports attempt times and call durations to
  `POST orders/<id>/contact` as dispute/SLA evidence. Informational only: it does not change
  task status. Permission: the `call_log` plugin makes the app request the Android **Phone**
  permission group (READ_CALL_LOG, WRITE_CALL_LOG, READ_PHONE_STATE, READ_PHONE_NUMBERS), not
  just call-log read. Reporting is best-effort (sent once, not queued or retried); the backend request is in
  `docs/BACKEND_CHANGES.md` (2.10).

## 2026-12-22
- ui: review fixes — finish QAR sweep (earnings breakdown tiles), mirror the wallet gold glow
  under RTL (`PositionedDirectional`), glow color via `EzzyColors.gold`; +RTL/large-text tests.
- ui: count-up animation on the wallet hero figures on load (reduce-motion aware).
- ui: `PressableScale` press cue (scale + haptic, reduce-motion aware); light status-bar icons
  on the navy splash/login via `AnnotatedRegion`.
- ui: branded splash (EzzySplash) replaces the cold-start spinner; login gets a navy backdrop,
  token-based error color (dark-mode safe) and a submit haptic.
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
