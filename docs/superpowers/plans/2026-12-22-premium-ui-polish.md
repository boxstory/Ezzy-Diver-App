# Premium UI/UX Polish Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Lift the driver app from "clean Material app" to "premium app" by giving it a branded type system, a deliberate gold accent, a branded login/splash, and consistent money/haptics/chrome — without regressing dark mode, reduce-motion, a11y, or offline use.

**Architecture:** Additive, token-first. All visual decisions route through `lib/theme.dart` (`EzzyColors` + `EzzyTokens` + a new `TextTheme`) and a few shared widgets (`fleet_widgets.dart`, `fmt.dart`, `motion.dart`). Screens stop hardcoding `fontSize:`/`Colors.red` and read theme tokens instead. A bundled font (no runtime fetch) keeps the app offline-safe.

**Tech Stack:** Flutter, Material 3, Provider. Bundled TTF font assets (no `google_fonts` network dependency). Existing `flutter test` widget-test harness.

**Spec:** The UI/UX premium audit produced this session (summarized in **Context** below). This plan is self-contained; executors need only this file.

## Context — the gaps this plan closes

The foundation is already strong (navy/gold tokens, full dark mode, layered elevation, a spacing/radii scale, animated shimmer skeletons, page transitions, `FadeInUp`, `Haptics`, reduce-motion + `MergeSemantics`). The remaining "stock Flutter" tells, highest-payoff first:

1. **No custom typeface / type scale** — [main.dart:67](../../../lib/main.dart#L67), [theme.dart:178](../../../lib/theme.dart#L178) set no `fontFamily`/`TextTheme`; sizes are hardcoded inline and inconsistent (`23/22/19/16/15/13.5/12.5/11.5/11`).
2. **First screen is the most generic** — cold-start is a bare spinner ([main.dart:76](../../../lib/main.dart#L76)); login is a plain scaffold ([login_screen.dart](../../../lib/screens/login_screen.dart)).
3. **Gold accent defined but unused** — barely appears; wallet hero even documents a "gold glow" it never renders ([fleet_widgets.dart:196](../../../lib/widgets/fleet/fleet_widgets.dart#L196)).
4. **Login bypasses tokens** — `Colors.red` / `Colors.black54` break dark mode ([login_screen.dart:94](../../../lib/screens/login_screen.dart#L94), [:111](../../../lib/screens/login_screen.dart#L111)).
5. **Money digits not tabular** — amounts jitter on refresh ([home_screen.dart:203](../../../lib/screens/home_screen.dart#L203)).
6. **Emoji for rating/greeting** — `⭐`/`👋` render per-platform ([home_screen.dart:106](../../../lib/screens/home_screen.dart#L106)).
7. **Currency label inconsistent** — "QAR" on cards vs "QR" on dashboard.
8. **Haptics uneven** — refresh fires one; primary buttons don't.

## Global Constraints

Every task's requirements implicitly include this section.

- **Platform:** Flutter, Material 3 (`useMaterial3: true`) — keep it.
- **Dark mode:** every new/changed color MUST resolve through `context.ez` (`EzzyTokens`) or `EzzyColors`. No raw `Colors.red`/`Colors.black*`/`Colors.white*` outside the navy hero (which is intentionally fixed).
- **Offline-safe:** the font ships as **bundled TTF assets** declared in `pubspec.yaml`. Do NOT add `google_fonts` or any runtime font fetch.
- **Accessibility:** honor the OS reduce-motion flag (`MediaQuery.disableAnimations`) for any new animation, exactly as `FadeInUp` does; keep `MergeSemantics` on stat/number groups; type tokens MUST scale with `MediaQuery.textScaler` (no fixed-height text boxes that clip at large scale).
- **RTL / Arabic:** app serves Qatar; nothing may hardcode `TextDirection.ltr` or left-only padding that breaks under RTL. Negative `letterSpacing` and tabular figures must still render Arabic-Indic and Latin digits without clipping.
- **Currency:** one label everywhere — **`QAR`** (two-decimal strings; never parse money to double).
- **Green bar:** `flutter analyze` → 0 errors; `flutter test` → all pass, at the end of every task.
- **Logging:** add one line to [docs/CHANGELOG.md](../../CHANGELOG.md) (above the marker, under today's date) **in the same commit** as each task — per the repo convention [[changelog-convention]].
- **Font choice:** **Inter** (static TTFs: Regular 400, Medium 500, SemiBold 600, Bold 700, ExtraBold 800), family name `Inter`. If assets are unavailable at execution time, fall back to family `null` (system) but still ship the `TextTheme` scale.

## Review Focus

Inputs the audit implies but no task's happy path exercises — each gets its test in the owning task:

- **Dark mode on the login error + splash** (Task 4): an auth error and the cold-start splash must use tokens, not `Colors.red`/a bare spinner, and must be legible on the dark scaffold.
- **Reduce-motion for the count-up** (Task 6): with `disableAnimations: true`, hero numbers must show their final value immediately, not animate.
- **Large text scale** (Task 1): at `textScaler` 1.5×, type tokens must not clip or overflow the stat tiles / card titles.
- **Offline first launch** (Task 1): with no network, text must still render in the bundled font (proves no runtime fetch).
- **RTL layout** (Task 3): the gold hairline/glow and rating icon must mirror correctly under `Directionality.rtl`.

---

### Task 1: Branded type system (font + `TextTheme` scale)

**Files:**
- Modify: `pubspec.yaml` (declare `assets/fonts/Inter-*.ttf` under `fonts:`)
- Create: `assets/fonts/Inter-Regular.ttf`, `Inter-Medium.ttf`, `Inter-SemiBold.ttf`, `Inter-Bold.ttf`, `Inter-ExtraBold.ttf`
- Modify: `lib/theme.dart` (add `_textTheme(...)`, wire `fontFamily` + `textTheme` into `_buildTheme`)
- Modify (apply tokens, drop inline `fontSize:`): `lib/screens/home_screen.dart`, `lib/widgets/task_card.dart`, `lib/widgets/fleet/fleet_widgets.dart`
- Test: `test/theme_type_test.dart`

**Interfaces:**
- Produces: `ThemeData.textTheme` populated with the scale below; `fontFamily == 'Inter'` (or `null` fallback). Later tasks read styles via `Theme.of(context).textTheme.*` and `context.ez`.

Type scale (the one decision the implementer can't make — map to Material slots; all `color` comes from `ez.textStrong`/`textMuted` at call sites, not baked in):

```dart
// in lib/theme.dart
TextTheme _textTheme(EzzyTokens t) => TextTheme(
  headlineMedium: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5), // screen hero / greeting
  titleLarge:     TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4, // hero stat values
                            fontFeatures: const [FontFeature.tabularFigures()]),
  titleMedium:    TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.2), // names
  titleSmall:     TextStyle(fontSize: 15, fontWeight: FontWeight.w700), // card titles
  bodyMedium:     TextStyle(fontSize: 14, fontWeight: FontWeight.w500), // default body
  bodySmall:      TextStyle(fontSize: 13, fontWeight: FontWeight.w500), // addresses/subtitles
  labelMedium:    TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600), // mini labels
  labelSmall:     TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500), // timestamps
);
```

- [ ] **Step 1: Write the failing test** `test/theme_type_test.dart`:
  - `test('theme defines the Inter type scale')`: build `MaterialApp(theme: ezzyTheme)`, read `Theme.of(context)`; assert `theme.textTheme.titleLarge!.fontWeight == FontWeight.w800`, `theme.textTheme.titleLarge!.fontSize == 20`, and `theme.textTheme.titleLarge!.fontFeatures!.any((f) => f.feature == 'tnum')`.
  - `test('hero/number styles use tabular figures')`: assert the same `tnum` feature on `titleLarge` and `headlineMedium`.
- [ ] **Step 2: Run to verify it fails** — `flutter test test/theme_type_test.dart` → FAIL (textTheme slots null / no features).
- [ ] **Step 3: Implement** `_textTheme(EzzyTokens)` in `lib/theme.dart` and set `fontFamily: 'Inter'` + `textTheme: _textTheme(tokens)` in `_buildTheme`. Declare the five Inter TTFs in `pubspec.yaml`. Replace the inline `fontSize:`/`fontWeight:` literals in the three listed widgets with `Theme.of(context).textTheme.*` (keep `color:` from `context.ez`).
- [ ] **Step 4: Run tests** — `flutter test test/theme_type_test.dart` → PASS; then `flutter test` (full suite, no regressions) and `flutter analyze` → 0 errors.
- [ ] **Step 5: Commit** — `feat(theme): bundled Inter font + semantic TextTheme scale` (+ CHANGELOG line).

---

### Task 2: Tabular money everywhere (`MoneyText`)

**Files:**
- Modify: `lib/widgets/fmt.dart` (add `MoneyText`)
- Modify: `lib/screens/home_screen.dart` (`_heroStat`, recent-activity amount), `lib/widgets/task_card.dart` (collect badge), `lib/screens/cod_screen.dart`
- Test: `test/money_text_test.dart`

**Interfaces:**
- Consumes: `amount2()`/`qar()` from `fmt.dart`, `context.ez`.
- Produces: `class MoneyText extends StatelessWidget` — `MoneyText(this.amount, {this.suffix = 'QAR', this.style, this.tone})`; renders the amount with `FontFeature.tabularFigures()` merged into `style`.

- [ ] **Step 1: Write the failing test** `test/money_text_test.dart`: pump `MoneyText('1234.50')`; find its `Text`; assert `text.style!.fontFeatures!.any((f) => f.feature == 'tnum')` and the string ends with `' QAR'`.
- [ ] **Step 2: Run to verify it fails** → FAIL (`MoneyText` undefined).
- [ ] **Step 3: Implement** `MoneyText` in `fmt.dart`; swap the raw amount `Text(...)`s in the listed files for `MoneyText(...)`. Standardize the label to `QAR` (fix the `QR` uses).
- [ ] **Step 4: Run tests** → PASS; `flutter test` full; `flutter analyze`.
- [ ] **Step 5: Commit** — `feat(ui): tabular MoneyText + consistent QAR label` (+ CHANGELOG).

---

### Task 3: Use the gold — wallet glow, hairline, real star

**Files:**
- Modify: `lib/widgets/fleet/fleet_widgets.dart` (`FleetWalletCard` gold accent)
- Modify: `lib/screens/home_screen.dart` (rating `⭐`→`Icon(Icons.star, color: gold)`; greeting drop/keep `👋` — replace with no emoji or a `WavingHand` icon)
- Test: `test/gold_accent_test.dart`

**Interfaces:**
- Produces: `FleetWalletCard` renders a subtle gold radial/soft glow layer and a 1px gold top hairline; keeps the navy gradient.

- [ ] **Step 1: Write the failing test** `test/gold_accent_test.dart`:
  - pump `HomeScreen` with seeded stats (rating 4.8); assert `find.text('⭐ 4.8')` is absent and an `Icon(Icons.star)` with `color == EzzyColors.gold` is present.
  - pump `FleetWalletCard(child: SizedBox())`; walk its decoration/stack and assert a layer using `EzzyColors.gold` (with alpha) exists.
- [ ] **Step 2: Run to verify it fails** → FAIL (emoji present / no gold layer).
- [ ] **Step 3: Implement** the gold glow + hairline in `FleetWalletCard` (a `Stack`/`BoxDecoration` gradient stop with `gold.withValues(alpha: ~0.14)`); replace the rating emoji with a gold star `Icon`; drop/replace the greeting emoji. Verify both under `Directionality.rtl` (Review Focus).
- [ ] **Step 4: Run tests** → PASS; `flutter test`; `flutter analyze`.
- [ ] **Step 5: Commit** — `feat(ui): gold wallet glow + hairline, vector rating star` (+ CHANGELOG).

---

### Task 4: Branded login + cold-start splash + token-only colors

**Files:**
- Create: `lib/screens/splash_screen.dart` (`EzzySplash` — logo + brand over the navy gradient)
- Modify: `lib/main.dart` (restore state → `EzzySplash`)
- Modify: `lib/screens/login_screen.dart` (navy-gradient backdrop + gold accent; `Colors.red`→`Theme error`, `Colors.black54`→`context.ez.textFaint`; haptic on submit)
- Test: `test/login_screen_test.dart` (extend), `test/splash_test.dart`

**Interfaces:**
- Consumes: `EzzyLogo`, `FleetWalletCard`'s gradient recipe (or reuse the gradient), `context.ez`, `EzzyColors.danger`.
- Produces: `class EzzySplash extends StatelessWidget`.

- [ ] **Step 1: Write the failing tests:**
  - `splash_test.dart`: pump `EzzyApp` in restoring state (auth `isRestoring == true` via a fake `AuthProvider`); assert `find.byType(EzzySplash)` and `find.byType(EzzyLogo)`, and **no** bare `CircularProgressIndicator` as the whole body.
  - `login_screen_test.dart`: pump `LoginScreen` in **dark** theme with `auth.error` set; find the error `Text`; assert its color `== EzzyColors.danger` (or `Theme.of(ctx).colorScheme.error`) and assert no descendant `Text` uses `Colors.black54`.
- [ ] **Step 2: Run to verify they fail** → FAIL (`EzzySplash` undefined; error is `Colors.red`).
- [ ] **Step 3: Implement** `EzzySplash`; point `main.dart`'s restore branch at it; restyle `LoginScreen` (navy gradient backdrop, gold accent on the logo/divider, token colors, `Haptics.selection()` in `_submit`).
- [ ] **Step 4: Run tests** → PASS; `flutter test`; `flutter analyze`.
- [ ] **Step 5: Commit** — `feat(ui): branded splash + login, token-only colors` (+ CHANGELOG).

---

### Task 5: Consistent haptics, pressed feedback, branded system chrome

**Files:**
- Modify: `lib/main.dart` (`AnnotatedRegion<SystemUiOverlayStyle>` / `SystemChrome` so status-bar icons match the surface)
- Modify: `lib/widgets/motion.dart` (add `PressableScale` — a tap wrapper that scales ~0.98 + fires `Haptics.selection()`, honoring reduce-motion)
- Modify: primary-action call sites (`FilledButton` in login already done in T4; wrap the task card / list rows' key actions where a press cue helps)
- Test: `test/motion_press_test.dart`

**Interfaces:**
- Consumes: `Haptics`, `MediaQuery.disableAnimations`.
- Produces: `class PressableScale extends StatefulWidget` — `PressableScale({required child, required onTap})`.

- [ ] **Step 1: Write the failing test** `test/motion_press_test.dart`: pump `PressableScale(onTap: ...)`; `tester.press`/tap → assert `onTap` fires; with `disableAnimations: true` assert no `ScaleTransition`/the child is returned unanimated.
- [ ] **Step 2: Run to verify it fails** → FAIL (`PressableScale` undefined).
- [ ] **Step 3: Implement** `PressableScale`; wrap the chosen primary actions; add `AnnotatedRegion` for system chrome in `main.dart`.
- [ ] **Step 4: Run tests** → PASS; `flutter test`; `flutter analyze`.
- [ ] **Step 5: Commit** — `feat(ui): pressable scale + haptics + branded system chrome` (+ CHANGELOG).

---

### Task 6: Count-up on hero numbers (reduce-motion-safe)

**Files:**
- Modify: `lib/widgets/motion.dart` (add `CountUp`)
- Modify: `lib/screens/home_screen.dart` (`_heroStat` wallet figures; optionally the "This Week" minis)
- Test: `test/count_up_test.dart`

**Interfaces:**
- Consumes: `MediaQuery.disableAnimations`, `MoneyText` (Task 2) for the rendered value.
- Produces: `class CountUp extends StatefulWidget` — `CountUp(this.end, {this.builder, this.duration})` tweening `0→end`.

- [ ] **Step 1: Write the failing test** `test/count_up_test.dart`:
  - with animations on: pump `CountUp(100)`; `pump()` a frame mid-duration → value `> 0 && < 100`; `pumpAndSettle()` → exactly `100`.
  - with `disableAnimations: true`: first frame already shows `100` (Review Focus).
- [ ] **Step 2: Run to verify it fails** → FAIL (`CountUp` undefined).
- [ ] **Step 3: Implement** `CountUp`; apply to the wallet hero figures in `home_screen.dart`.
- [ ] **Step 4: Run tests** → PASS; `flutter test`; `flutter analyze`.
- [ ] **Step 5: Commit** — `feat(ui): reduce-motion-safe count-up on hero figures` (+ CHANGELOG).

---

## Final verification

- [ ] `flutter analyze` → 0 errors (only pre-existing SDK `info` deprecations).
- [ ] `flutter test` → whole suite green.
- [ ] Manual (emulator, both themes): login → splash → dashboard; toggle dark mode; set OS large-text 1.5× and reduce-motion; confirm no clipping, no animation, tokens hold.
- [ ] [docs/CHANGELOG.md](../../CHANGELOG.md) has one line per task under 2026-12-22.

## Self-review notes

- **Coverage:** audit gaps 1–8 map to Tasks 1 (1), 2 (5,7), 3 (3,6), 4 (2,4), 5 (8), 6 (Tier-3 count-up). Tier-3 "empty-state illustration" is intentionally **out of scope** (needs art assets).
- **Type consistency:** `MoneyText` (T2) is consumed by `CountUp` (T6); `EzzySplash` (T4) and `PressableScale`/`CountUp` (T5/T6) all live where their Interfaces block says.
- **Proportion:** one code block (the type scale) is the only non-derivable decision; everything else is signatures + test assertions.
- **Risk:** visual polish resists unit tests — tests here pin the *structural* facts (features set, tokens used, widgets present, reduce-motion honored); the final manual pass covers the look. A fresh reviewer could accept/reject each task independently.
