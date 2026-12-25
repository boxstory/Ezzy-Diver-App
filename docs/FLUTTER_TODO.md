# EZZY Driver app (Flutter): to-do prompt

> **Repo status (2026-12-21):** Every code item in the paste-ready prompt below is
> **already implemented in this repo and covered by tests** — see the mapping in
> "Implementation status" immediately below. This file preserves the original
> paste-ready prompt (it is the counterpart of the backend repo's
> `docs/driver-app/FLUTTER_TODO.md`).
>
> **Do NOT "build the API client from scratch" (prompt step 0).** That line was written
> for a greenfield app. This repo already has a working client
> (`lib/services/ezzy_api_service.dart`, `rest_api_service.dart`, `mock_api_service.dart`)
> that talks to the Django EZZY `DeliveryTask` backend (DRF Token, trailing-slash paths,
> integer COD). The wire contract is **isolated** to `ezzy_api_service.dart` +
> `lib/models/task_mapper.dart` so moving to the clean `/api/v1/` paths/field names is a
> one-file switch. All prompt items were delivered additively per
> [docs/superpowers/plans/2026-12-20-driver-app-backend-integration.md](superpowers/plans/2026-12-20-driver-app-backend-integration.md)
> (Tasks 1–11). Full field/rule/message detail: [BACKEND_CHANGES.md](BACKEND_CHANGES.md).

---

## Pre-production checklist

- [ ] **Re-secure the screen before production.** `FLAG_SECURE` (blocks
  screenshots / screen recording / the recent-apps thumbnail) is currently
  **gated to release builds only** — debug builds skip it so the app can be
  screenshotted and screen-driven during development
  (`android/app/src/main/kotlin/com/ezzydelivery/driver/MainActivity.kt`).
  Release builds are non-debuggable, so they still get `FLAG_SECURE` — but
  before the final production release, **verify the shipped release build has it
  active**, and decide whether to remove the debug gate entirely so every build
  is secured. (Disabled during dev on 2026-12-25.)

---

## Implementation status

| Prompt § | What it asks | Status | Code | Tests |
|---|---|---|---|---|
| 0 | API client (login, refresh, logout, orders, status, proof, fail, postpone, daily report, location, devices, proof image), Bearer token, typed `AuthSession`/`Order`, decimal-string money, driver-only endpoints | ✅ Done (adapted to the existing Django wire, not rebuilt) | `services/ezzy_api_service.dart`, `rest_api_service.dart`, `mock_api_service.dart`, `session_store.dart`, `models/order.dart` | `ezzy_api_service_test.dart`, `wire_details_test.dart` |
| 1 | Money at the door — `collect`/`refund` read, decimal `collectedAmount`, `paymentMethod`, `paymentSplit`, `paymentReference`, `feeUnpaidReason`, `refundPaid`/`refundAmount`, `otp`, 422/409/200-retry handling | ✅ Done | `models/order.dart` (`Collect`/`Refund`), `widgets/dialogs.dart` (`_ProofDialog`), `services/*` `addProofOfDelivery(...)` | `order_test.dart`, `proof_result_test.dart`, `proof_dialog_test.dart`, `mock_cod_test.dart` |
| 2 | Errors & sessions — show server `message` verbatim; 403 / "cancelled" drop+reload vs other-409 keep; 401 refresh-once / account-off; no re-login on start; second-phone sign-out | ✅ Done | `services/api_exception.dart` (`rateLimited`), `state/orders_provider.dart`, `state/auth_provider.dart` | `error_handling_test.dart` |
| 3 | Push — register FCM token after sign-in + on rotation; `orders_changed` → reload; 45s poll fallback | ✅ Done (sends nothing until EZZY Firebase key is on the server) | `services/push_service.dart`, `screens/home_shell.dart` | `push_service_test.dart`, `home_shell_test.dart` |
| 4 | Smaller additions — GPS on proof/fail, `reasonCode` picker + free-text `reason`, `Order.note`, optional fail `photo` / proof `signature`, "Email or username" + "Forgot password?" | ✅ Done | `services/location_service.dart`, `widgets/dialogs.dart` (`_FailureDialog`), `widgets/task_card.dart`, `screens/login_screen.dart` | `location_oneshot_test.dart`, `fail_flow_test.dart`, `login_screen_test.dart` |
| 5 | Proof photo cache — key by order `id` + `updatedAt`, reload on expired link | ✅ Done | `widgets/task_card.dart` (`_proofImage`, `ValueKey('${id}:${updatedAt}')` + `errorBuilder`) | `proof_photo_test.dart` |

**Verification:** `flutter analyze` → 0 errors (only pre-existing SDK `info` deprecations).
`flutter test` → see the suite (`test/`). CLI note: builds/`flutter run` need a JDK that
only Android Studio supplies here; `analyze` and `test` run from the CLI.

## External blockers (not code — the EZZY office must do these)

- [ ] **EZZY Firebase project.** Server needs its key file; the app needs
  `google-services.json` (Android) and `GoogleService-Info.plist` (iOS) from the **same**
  project. Until then push sends nothing and the app falls back to the 45-second poll.
  (`android/app/google-services.json` is present in the working tree but untracked —
  confirm it is EZZY's real project before relying on push; the iOS plist is still needed.)
- [ ] **Demo driver account.** Created by the office with `seed_driver_app_demo` once the
  owner approves a live run. Test only against this account, never real customer orders.

---

## Original paste-ready prompt (for reference / the backend repo)

````text
You are updating the EZZY Driver app (Flutter, Android and iOS). Its backend is LIVE at
https://ezzydelivery.qa/api/v1/. docs/BACKEND_CHANGES.md is the whole contract: section 6
is the self-contained base endpoint reference you build the app's API client against
(URLs, auth, AuthSession and Order shapes), and sections 1 to 5 add the OPTIONAL fields,
rules and server messages on top. Read it before you start — section 6 first.

Ground rules
- Build the wire exactly as section 6 and this list define it. Do not invent a request or
  response shape the backend did not document, and add only what is named here.
- Every new response field can be missing or null. Parse defensively.
- Money amounts are decimal STRINGS with two places ("250.00"). Never turn them into
  doubles, and send them back as strings.
- On every 4xx, show the server's `message` exactly as sent. It is written for drivers.
- Paths have no trailing slash. Every timestamp you send carries Z or an offset.
- Test only with the demo driver account the EZZY office gives you, never on real
  customer orders.
- Update API.md and add tests for each change. Ask before changing anything outside
  this list.

Work in this order. Do 0 first; then ship 1 and 2 together, because without them the app
cannot close a cash-on-delivery job.

0. [ ] BUILD THE API CLIENT FROM SCRATCH (do this first; section 6)
   There is no API client to reuse — write the whole networking layer against section 6.
   a. Point it at the base URL https://ezzydelivery.qa/api/v1/ (HTTPS only). Paths have no
      trailing slash.
   b. Model the two payloads in section 6 as typed classes: AuthSession and Order, with
      every field it lists. Parse money as decimal strings, never doubles. Every field
      outside the base Order shape (collect, refund, note, …) can be missing or null — make
      it nullable and parse defensively.
   c. Write one typed call per driver endpoint in section 6, matching each verb, path,
      request body and response exactly: login, refresh, logout, orders list (with
      from/to/cursor/limit paging), status, proof (multipart with the photo file), fail,
      postpone, daily report, location, devices, and the /proofs/{token} image fetch.
   d. Build the auth/token store: keep the AuthSession, send
      `Authorization: Bearer <accessToken>` on every call except /auth/login and
      /auth/refresh, refresh the ~15-minute access token with /auth/refresh, and follow
      the session rules in step 2.
   e. Parse every error as a body of exactly `{"message": "..."}` alongside its HTTP
      status, and surface the message to the UI (step 2). Send /proof and /fail as
      multipart; send JSON bodies everywhere else.
   f. Call ONLY the driver endpoints in section 6. Never call an admin/* path: those are
      the office surface, not the driver app.

1. [ ] MONEY AT THE DOOR (blocks launch; section 1)
   a. Parse `collect` and `refund` on Order. When `collect` is not null, show
      "Collect <amount> QAR" on the order card and on the delivery screen.
   b. Delivery screen, when `collect` is not null: ask what the customer paid
      (`collectedAmount`, prefilled with `collect.amount`, editable for a part payment)
      and how (`paymentMethod`: cash, pos or fawran). Allow a two-way payment with
      `paymentSplit`; its parts must add up to `collectedAmount`. Ask for
      `paymentReference` when the method is pos or fawran. When `collect.fee` is above
      0, offer "Customer did not pay the fee" (`feeUnpaidReason`: seller_pays or
      customer_refused). If the customer paid nothing, send the driver to Fail instead.
   c. When `refund` is not null, the driver confirms the refund was handed over: send
      `refundPaid=true` and `refundAmount`.
   d. Send all of these as extra multipart text fields on POST /orders/{id}/proof.
   e. Handle every /proof answer in section 1d. On 422, stay on the screen so the
      driver can correct the entry. On 409, show the message and keep the order in the
      list. A retry of a delivery that already went through returns 200: treat it as
      success.
   f. Delivery code: always offer an optional "Delivery code" field (`otp`). On 422
      "Enter the delivery code the customer received." or "Wrong delivery code.",
      focus that field. If the code was right but the delivery was refused for another
      reason, keep the code and send it again with the next try.

2. [ ] ERRORS AND SESSIONS (sections 2.1, 2.2, 3 and 5)
   a. Show `message` from every 403, 409, 422 and 429.
   b. On 403 for an order, or 409 "This order was cancelled.", remove the order from
      the local list and reload. On any other 409, keep the order, show the message and
      reload that order.
   c. On 401 "Your session has expired. Sign in again.", call /auth/refresh once; if
      that fails too, go to sign-in. On 401 "Your account can no longer use the app.
      Contact operations.", go to sign-in, show the message, and do not retry.
   d. Never sign in on app start. Keep the session and refresh it. Sign-in is limited to
      10 tries per email in 15 minutes (429), and successful sign-ins count too.
   e. If a refresh response is lost, retry with the SAME refresh token within 60
      seconds. An older refresh token signs the driver out everywhere.
   f. Signing in on a second phone signs the first phone out. The first phone then gets
      401 and must land on sign-in cleanly, without a loop.

3. [ ] PUSH (section 2.3)
   Register the FCM token with POST /driver/devices ({token, platform: android|ios})
   after sign-in and every time Firebase rotates it. On a data message
   {"type":"orders_changed"}, reload the order list. Keep the 45-second poll as the
   fallback. The app must be built against EZZY's Firebase project: the office gives you
   google-services.json and GoogleService-Info.plist. Tokens from any other Firebase
   project never receive anything.

4. [ ] SMALLER ADDITIONS (sections 2.4 to 2.9)
   - Send `lat` and `lng` with /proof and /fail when the phone has a fix.
   - Add a `reasonCode` picker on /fail, and keep the free-text `reason`: it is still
     required.
   - Show `Order.note` on the order screen.
   - Optional `photo` on /fail (multipart). Optional `signature` image on /proof.
   - Sign-in screen: label the field "Email or username". Add a "Forgot password?" link
     that opens https://ezzydelivery.qa/password/reset/request/ in the browser.

5. [ ] PROOF PHOTO CACHE (section 1e)
   `proofUrl` changes on every response and expires after 7 days. Cache proof photos by
   order id plus `updatedAt`, never by URL. On 404 "This photo link has expired.",
   reload the order.

Do NOT build anything in section 4: the duty switch, cash hand-in, pickups from sellers,
partial delivery, exchanges and returns. They stay in the EZZY web app.

Done when:
- The app talks to https://ezzydelivery.qa/api/v1/ and every base call in section 6
  (sign in, refresh, order list, start, proof, fail, postpone) succeeds against the demo
  driver account with the shapes section 6 documents.
- A cash-on-delivery job can be delivered paid in cash, by POS with a reference, by
  Fawran with a reference, split between cash and Fawran, and as a part payment.
- A return job with a refund can be delivered only after the refund is confirmed.
- Every message in sections 1d and 5 reaches the driver word for word, and the app
  reacts as above (stay, reload, or drop the order).
- After an office assignment, the job shows on the phone within seconds when push
  works, and within 45 seconds when it does not.
- Signing in on a second phone sends the first phone to sign-in, with no loop.
````
