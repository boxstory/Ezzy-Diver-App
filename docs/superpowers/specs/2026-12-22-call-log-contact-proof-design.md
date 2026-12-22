# Call-Log Contact Proof — Design Spec

**Date:** 2026-12-22
**Status:** Draft for review
**Path type:** Architectural (crosses Flutter app ↔ Django backend; adds a native permission + plugin)

---

## 1. Purpose

When a driver taps **Call** on an order, capture the resulting phone call(s) —
how many attempts and how long each lasted — and attach that record to the
order as **dispute/SLA evidence**. The office can then see, for a failed or
disputed delivery, whether the driver genuinely tried to reach the customer
("called 3× over 12 min, never answered") rather than taking the driver's word
for it. A connected call also advances the task's contact status
automatically.

### Success criteria
- A cellular call the driver places via an order's Call button is recorded
  against that order with its **start time, duration, and type**.
- Multiple attempts to the same number — whether from repeated Call-button taps
  or redials inside the dialer — are each counted exactly once.
- A connected call (duration > 0) auto-sets the task to **`contacted`**; a set
  of only-unanswered attempts auto-sets **`non_reachable`**.
- The record survives offline (queued and synced like every other action) and
  app restarts.
- The driver's unrelated personal call history is never read or uploaded.

---

## 2. Scope & platform

- **Android only.** Distributed as an APK outside the Play Store, so the
  `READ_CALL_LOG` restriction (Play policy, not an OS block) does not apply.
- **iOS:** no behaviour change. iOS exposes no call-log API, so the Call button
  works exactly as today with no tracking, no permission prompt. All new code is
  guarded by `Platform.isAndroid` and the iOS build must still compile and pass
  tests.
- **Native cellular calls only.** WhatsApp / VoIP calls are invisible to every
  Android app and are explicitly out of scope (see §4).

---

## 3. Honest limitations (what this evidence can and cannot prove)

This is **best-effort auditable evidence, not tamper-proof proof.** The office
must not treat it as absolute. Documented so no one over-trusts it later:

- A driver can **deny the call-log permission** → calls work but nothing is
  recorded. The record therefore carries a "tracking unavailable" state so the
  office can distinguish "no attempts" from "tracking was off".
- A driver can **call from a second phone** → no record on the work phone.
- A driver can **call via WhatsApp** → uncapturable.
- Duration > 0 means the line was open; it is strong but not absolute proof the
  *customer* (vs voicemail) answered.

The only tamper-proof alternative is masked calling through a telephony provider
(server-side call records). That was considered and rejected for cost and the
APK/Android-only constraint. If disputes later demand hard proof, that path
remains open and is noted in §13.

---

## 4. Architecture

Five units, each independently testable:

| Unit | Responsibility | Depends on |
|---|---|---|
| `CallLogSource` (interface) + `AndroidCallLogSource` | Read outgoing call-log entries in a date range. Abstracted so tests inject fake entries. | `call_log` plugin |
| `PhoneMatch` (pure functions) | Normalize numbers; match an entry to an anchor; the window+watermark attempt algorithm. | nothing (pure) |
| `ContactTracker` | Record Call-button taps as **anchors**; on app resume, reconcile the call log into **attempts**; dispatch them; advance the watermark. Persists anchors + watermark to `SharedPreferences`. | `CallLogSource`, `PhoneMatch`, `OrdersProvider`, `permission_handler` |
| `OrdersProvider.logContact(...)` | Optimistically set task status and queue a `'contact'` action (reuses `_apply`). | `OfflineQueue`, `ApiService` |
| Contact UI (consent dialog + order display) | One-time permission rationale; show the attempt summary on the task card / detail sheet. | `ContactTracker`, `ContactSummary` model |

### Why a dedicated `ContactTracker` rather than piggybacking `home_shell`
The reconcile-on-resume logic needs persisted anchors + watermark and must run
regardless of which screen is open. `home_shell`'s existing
`didChangeAppLifecycleState` (lib/screens/home_shell.dart:107) calls into the
tracker on `resumed`; the tracker owns all the state and logic. Keeps
`home_shell` thin and the tracker unit-testable without a widget tree.

---

## 5. Data model & the attempt-matching algorithm

### 5.1 Types (Dart)

```
class ContactAnchor {        // persisted, one per un-reconciled Call tap
  String orderId;
  int taskId;                // info.taskId — the backend's action target
  String number;             // normalized recipient number
  DateTime tappedAt;
}

class ContactAttempt {       // one matched OUTGOING call-log entry
  DateTime startedAt;        // call-log entry date
  int durationSec;           // 0 = placed but unanswered/cancelled
  bool get connected => durationSec > 0;
}
```

### 5.2 Number normalization (`PhoneMatch.normalize`)
Strip all non-digits; drop a leading `974` country code; compare the **last 8
digits** (Qatar local numbers are 8 digits). So `+974 5512 3456`, `97455123456`
and `55123456` all match. Entries with fewer than 8 comparable digits (private /
withheld numbers) never match and are ignored.

### 5.3 The window + watermark rule (`PhoneMatch.attemptsFor`)
State: a single persisted **watermark** = the latest call-log entry date already
turned into an attempt (epoch-ms; initialized to the first anchor's `tappedAt`).

On reconcile, query the call log once for entries dated
`>= min(tappedAt over active anchors)` (bounds what is read — privacy, §11), then
for each **outgoing** entry keep it iff **all**:
1. its number matches some active anchor (last-8 rule), **and**
2. `entry.date >= thatAnchor.tappedAt`, **and**
3. `entry.date > watermark`.

Attribute each kept entry to the active anchor with the **most recent
`tappedAt <= entry.date`** for that number. Group kept entries by anchor →
`List<ContactAttempt>` per order. Then set `watermark = max(entry.date)` over all
kept entries.

This makes **3 redials = 3 attempts**, counts each call exactly once across
multiple taps/redials/app-restarts, ignores calls to other numbers, and records
nothing when the driver taps Call but never dials (no matching entry).

### 5.4 `ContactSummary` (returned by backend on the order JSON)
New optional `contact` block on the order, parsed into:
```
class ContactSummary {
  int attempts;
  DateTime? lastCallAt;
  int longestDurationSec;
  String outcome;            // contacted | non_reachable | none
  bool trackingUnavailable;  // permission denied on the device
}
```
Added as `Order.contact` (nullable, like `info`), surfaced on the task card /
detail sheet. Absent on older servers → null → UI shows nothing.

---

## 6. Flow (data flow)

```
Driver taps Call (order has recipientPhone + info.taskId, Platform.isAndroid)
      │
      ├─ ContactTracker.onCallTap(order): ensure permission (§7); if granted,
      │     persist a ContactAnchor{orderId, taskId, number, tappedAt=now}
      │
      └─ existing callPhone(number)  →  tel: launches the native dialer
                                        (unchanged; always runs even if denied)

… driver places 0..n calls, returns to the app …

App resumes  →  home_shell lifecycle → ContactTracker.reconcile()
      │
      ├─ permission still granted? else mark anchors trackingUnavailable, drop them
      ├─ query CallLogSource since earliest active anchor.tappedAt
      ├─ PhoneMatch.attemptsFor(entries, anchors, watermark) → per-order attempts
      ├─ for each order with ≥1 new attempt:
      │     outcome = any(connected) ? contacted : non_reachable
      │     OrdersProvider.logContact(orderId, taskId, attempts, outcome)
      │        → optimistic: info.withStatus(outcome), pendingSync
      │        → queue 'contact' action  → ApiService.logContactAttempts(...)
      ├─ advance + persist watermark
      └─ clear reconciled anchors
```

### Offline
`logContact` goes through `OrdersProvider._apply` → `OfflineQueue`, so a contact
record made with no signal is queued and synced on the next refresh, in order,
exactly like start/deliver/fail. Reconciliation itself needs no network.

---

## 7. Permission & consent UX

- Add `<uses-permission android:name="android.permission.READ_CALL_LOG"/>` to
  `android/app/src/main/AndroidManifest.xml`.
- The **first** time the driver taps Call on a trackable order, show a one-time
  rationale dialog (plain language): *"Ezzy uses Android's Phone permission, which includes access to your call log, to record the duration and result of calls you make to customers from an order. This is kept as delivery evidence for the office."* Then request
  `READ_CALL_LOG` via `permission_handler`.
- **Denied / permanently denied:** the call still launches (`tel:` always runs).
  No anchor is stored; the next contact record for that order is sent with
  `trackingUnavailable = true` so the office sees tracking was off, not that the
  driver made no attempt. Offer a "turn on in Settings" affordance but never
  block calling.

---

## 8. Status auto-update logic

- Connected attempt (duration > 0) → task status **`contacted`** (sticky; a
  later unanswered attempt never downgrades a `contacted` order).
- Only-unanswered attempts and not already `contacted` → **`non_reachable`**.
- These live in `info.taskStatus` (not `OrderStatus`), set optimistically with
  `info.withStatus(...)` and confirmed by the backend — mirrors `acceptOrder`
  (lib/state/orders_provider.dart:232). The normal deliver/fail/postpone flow
  still supersedes them; contact status is intermediate, not terminal.

---

## 9. Backend contract (to be written into `docs/BACKEND_CHANGES.md`)

A new **request** for the backend team/repo (not implemented in this app repo):

**Endpoint:** `POST /driver/tasks/<task_id>/contact-log` (align path with
existing driver_api conventions).

**Request body:**
```json
{
  "attempts": [
    {"startedAt": "2026-12-22T09:14:03Z", "durationSec": 0},
    {"startedAt": "2026-12-22T09:18:41Z", "durationSec": 37}
  ],
  "outcome": "contacted",
  "trackingUnavailable": false
}
```
- Append-only: the server **adds** these attempts to the task's contact log
  (idempotency key = `startedAt` + `taskId` so a re-sent queued action does not
  double-insert).
- Server sets `task_status` to `outcome` when the transition is valid
  (`contacted` is sticky-positive; never overwrite a terminal status).
- Response: the **updated order JSON** (same shape as other actions return),
  now including the new `contact` block (§5.4).

**Order JSON gains** a `contact` block on every order read:
```json
"contact": {
  "attempts": 2, "lastCallAt": "2026-12-22T09:18:41Z",
  "longestDurationSec": 37, "outcome": "contacted", "trackingUnavailable": false
}
```

---

## 10. Changes to existing app code

- `pubspec.yaml`: add `call_log` and `permission_handler` (verify neither is
  already present; reuse if so).
- `AndroidManifest.xml`: add `READ_CALL_LOG` uses-permission.
- `lib/models/order.dart`: add `ContactSummary` + `Order.contact`, parse `contact`
  in `fromJson`, include in `toJson`/`copyWith`.
- `lib/services/api_service.dart`: add `logContactAttempts(int taskId,
  List<ContactAttempt>, {required String outcome, required bool trackingUnavailable})`.
- Implement it in the REST/Ezzy/Mock/Hybrid api services.
- `lib/services/offline_queue.dart`: add `'contact'` case to `PendingAction.run`.
- `lib/state/orders_provider.dart`: add `logContact(...)` via `_apply`.
- New `lib/services/contact/` : `call_log_source.dart`, `phone_match.dart`,
  `contact_tracker.dart`.
- Route the three Call taps (lib/widgets/dialogs.dart:848,
  lib/widgets/task_card.dart:55, lib/widgets/task_detail_sheet.dart:124) through
  `ContactTracker.onCallTap(order)` which records the anchor then calls the
  existing `callPhone`.
- `lib/screens/home_shell.dart`: call `ContactTracker.reconcile()` on `resumed`.
- Task card / detail sheet: show the contact summary when `order.contact != null`.
- `docs/CHANGELOG.md`: update alongside the code (per changelog convention).

---

## 11. Privacy

- The call log is queried only with `dateFrom = earliest active anchor.tappedAt`,
  so the app **never reads an entry older than a Call-button tap**. The driver's
  prior personal history is never touched.
- Only entries matching an order's recipient number are turned into attempts;
  everything else is discarded in memory and never persisted or uploaded.
- Uploaded data is limited to `{startedAt, durationSec, type}` per matched call.
- The consent dialog states this plainly before the first permission request.

---

## 12. Testing strategy

- **`PhoneMatch` (pure, highest value):** number normalization cases
  (+974/974/local/withheld); 3-redial → 3 attempts; watermark prevents
  double-count across two reconciles; calls to other numbers ignored; tap with no
  call → zero attempts; multiple anchors same number attributed by nearest tap.
- **`ContactTracker`:** inject a fake `CallLogSource` + fake `OrdersProvider`;
  assert anchors persist/clear, watermark advances, `trackingUnavailable` set when
  permission denied, Android-guard no-ops on iOS.
- **`OrdersProvider.logContact`:** optimistic `info.withStatus` + queued action
  with a fake `ApiService`; offline → stays queued.
- **Order model:** `fromJson(toJson())` round-trips `contact`; absent block → null.
- **Consent dialog:** shows once, calling proceeds whether granted or denied.
- All new work is TDD (tests first), per the repo's existing suite.

---

## 13. Out of scope / future

- Masked calling via a telephony provider (tamper-proof proof) — only if disputes
  demand it later.
- WhatsApp / VoIP call capture — impossible on the platform.
- iOS call tracking — impossible on the platform.
- Reading calls dialed outside the app's Call button (rejected: privacy +
  matching ambiguity; see Approach C in brainstorming).

---

## 14. Open questions
None outstanding. The backend endpoint path/shape in §9 is a proposal for the
backend team to confirm when the `BACKEND_CHANGES.md` request is picked up.
