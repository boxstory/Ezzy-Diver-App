# EZZY Delivery: known gaps and their status

Last updated for app version 1.2.0. The backend is out of scope for this repo (the backend team owns it). There are two lists:

- **Part A**: API and backend-connection gaps, found by reading the code. They are fixed in this update, except where the status says otherwise.
- **Part B**: product gaps, things a real driver app needs. Most of them are still open.

Status: ✅ fixed in the app · 🟡 partly fixed / needs the backend · ❌ open

---

## Part A: API and backend-connection gaps

| # | Gap | Where it was | Status | What changed |
|---|---|---|---|---|
| A1 | No real backend implementation, and no HTTP package | `api_service.dart`, `pubspec.yaml` | 🟡 | Added `RestApiService` (package `http`). It is used when `API_BASE_URL` is set. The server itself still has to be built to match [API.md](API.md). |
| A2 | Login returned no token | `ApiService.login`, `User` | ✅ | `login` returns an `AuthSession` with access token, refresh token and expiry. Every request sends `Authorization: Bearer …`. |
| A3 | Fake session: name and email in plain storage, never checked | `auth_provider.dart` | ✅ | Tokens are kept in secure storage (`SessionStore`, Keychain / Keystore). An expired token is refreshed automatically on a 401. If the refresh fails, the driver is signed out with a message. |
| A4 | Logout didn't tell the server, and `prefs.clear()` wiped all local data | `auth_provider.dart` | ✅ | `POST /auth/logout` revokes the refresh token, and only the session key is deleted. The driver is warned if changes are still unsynced. |
| A5 | No `Order.fromJson` | `models/order.dart` | ✅ | Added `Order`, `User`, `AuthSession`, `TimeWindow` and `GeoPoint` `fromJson`. |
| A6 | `toJson` was lossy: address merged into one field, pickup and proof dropped | `models/order.dart` | ✅ | `toJson` now writes every field, and `fromJson(toJson(o))` gives back the same order. A test covers this. |
| A7 | Proof photo was only a local file path | `addProofOfDelivery` | ✅ | The photo is uploaded as multipart (`POST /orders/{id}/proof`, 60 s timeout). The server returns the stored URL. |
| A8 | Postpone sent a display string, not a date | `postponeOrder`, `deliveryWindow` | ✅ | The app sends `scheduledAt` as UTC ISO-8601. Windows are `TimeWindow` with real start and end times and are shown in local time. A time in the past is rejected. |
| A9 | `getOrders` had no driver, date filter or paging | `ApiService.getOrders` | ✅ | Added `from`, `to`, `cursor` and `limit`. The driver comes from the token, never from a parameter. The app loads every page. |
| A10 | Raw `Exception` text; no handling for timeout, no network, 401 or 5xx | all services | ✅ | Added `ApiException` with typed kinds and a friendly `userMessage` for each. The UI no longer shows raw error text. |
| A11 | No retries and no offline queue: updates lost when the signal drops | `orders_provider.dart` | ✅ | Added `OfflineQueue`, saved on the phone and sent in order. Changes show at once with a "waiting to sync" icon, and a counter appears in the top bar. Rejected changes are rolled back and the driver is told. |
| A12 | No live updates: new orders appeared only after pull-to-refresh | `orders_provider.dart` | ✅ | Push notifications refresh the list at once (B6). Polling every 45 s and on app resume is the fallback. |
| A13 | No server URL setting and no test/production switch | none | ✅ | Added `lib/config.dart`: `--dart-define=API_BASE_URL=…`. With no URL, the app uses the mock. |
| A14 | Gemini API key was used inside the app | `report_service.dart` | ✅ | Removed `google_generative_ai`. The report now comes from `GET /driver/reports/daily`, so the key stays on the server. If the server can't be reached, the app shows a local summary. |
| A15 | No phone or GPS fields | `models/order.dart` | ✅ | Added recipient phone (tap to call), driver phone, and pickup and drop-off coordinates; maps open on the exact point when coordinates are sent. |
| A16 | No server-side rules: anyone calling the API could mark an order delivered without a photo | backend | ❌ | Can't be fixed in the app. The required rules are listed in [API.md](API.md#server-rules-must-have) for whoever builds the backend. |
| A17 | Repo still had the React `package-lock.json`, and `.gitignore` was for Node | repo root | ✅ | Deleted the lock file and wrote a Flutter `.gitignore` that also ignores `.env` files. |

**Direct database access in the app: none.** There was none before and there is none now. The app only talks to the backend over HTTPS. It must never hold database passwords or connect to a database directly; only the server does that.

---

## Part B: product gaps (what a real driver app still needs)

| # | Gap | Why it matters | Status | Suggested fix |
|---|---|---|---|---|
| B1 | No real backend or database | Nothing reaches the office | 🟡 | The app side is ready (A1). Build the server to match [API.md](API.md), or use Firebase or Supabase. |
| B2 | Fake demo login | Anyone could log in | 🟡 | The app side is ready (A2–A4). The server needs real accounts, password hashing and a password-reset flow. |
| B3 | Proof photos not uploaded | The office never sees them | 🟡 | The app uploads (A7). The server must store the photos in S3, GCS or Firebase Storage. |
| B4 | No GPS or live driver location | Dispatch can't see drivers | ✅ | An **On duty** switch in the top bar shares the location (`geolocator`) at most once a minute to `POST /driver/location`. Foreground only, and paused in the background. It asks for permission and links to Settings if refused. |
| B5 | No in-app navigation | Drivers must switch apps | ✅ | A **Navigate** button opens turn-by-turn Google Maps: to the pickup before the order is started, to the customer after. |
| B6 | No push notifications | Drivers aren't told about new or changed orders | ✅ (app) | `PushService` (FCM) registers the phone with `POST /driver/devices` and refreshes on each push. **You still need** a Firebase project with `google-services.json` and `GoogleService-Info.plist` (see README), and the server must send the pushes. Without them the app falls back to polling. |
| B7 | Offline mode | Drivers lose signal often | ✅ | Unsent changes are queued (A11), and the last order list is cached on the phone, so it shows even after a cold start with no signal. The cache is cleared on logout. |
| B8 | No admin or dispatcher side | Nobody can create or assign orders | ❌ (backend) | Left to the backend team, by agreement. |
| B9 | AI key in the app | Key theft | ✅ | Fixed by A14. |
| B10 | No way to contact the customer | Drivers need to reach recipients | ✅ | Tap-to-call when the order has a phone number (A15). |
| B11 | Never built or tested on a device | Unknown compile and runtime errors | 🟡 | Added the GitHub Actions workflow `.github/workflows/build.yml`. Every push runs analyze, the tests and an APK build, so the APK can be downloaded from GitHub on a phone. **This code has still not been compiled**: check the first Actions run. |
| B12 | No customer signature or OTP at handover | Disputes over "not received" | ✅ (app) | The proof dialog adds optional *Received by* and *Delivery code* fields, sent with the photo. The server decides which orders need a code and checks it. A drawn signature was not added. |
| B13 | No crash reporting or analytics | Bugs in the field go unseen | ✅ (app) | `ErrorReporter` catches uncaught errors and sends them to `POST /app/errors`, at most 5 a minute. Swapping in Sentry or Crashlytics later is a one-file change. |
| B14 | iOS and Android permission texts not set | The camera crashes on iOS without them | ✅ | `scripts/setup_platforms.sh` creates `android/` and `ios/`, then adds the camera, photo, location, notification, `tel` and `https` entries. CI runs it automatically. |
