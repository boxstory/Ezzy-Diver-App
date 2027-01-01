import 'package:material_ui/material_ui.dart';

/// EZZY driver palette, ported from the PWA (`fleet-pwa-modern.css`).
/// The brand is navy (#001f3f) with a sparing gold accent; the rest are the
/// PWA's semantic + neutral tokens.
class EzzyColors {
  EzzyColors._();

  // Brand
  static const navy = Color(0xFF001F3F); // primary / dark text
  static const navyDark = Color(0xFF001233);
  static const navyGradient = Color(0xFF0A2540); // gradient end
  static const gold = Color(0xFFF7C000); // accent / wallet glow

  // Semantic
  static const success = Color(0xFF10B981);
  static const successLight = Color(0xFFD1FAE5);
  static const warning = Color(0xFFF59E0B);
  static const warningLight = Color(0xFFFEF3C7);
  static const danger = Color(0xFFEF4444);
  static const dangerLight = Color(0xFFFEE2E2);
  static const info = Color(0xFF3B82F6);
  static const infoLight = Color(0xFFDBEAFE);

  // Neutrals
  static const scaffold = Color(0xFFF8FAFC);
  static const surface = Colors.white;
  static const border = Color(0xFFE5E7EB);
  static const grey900 = Color(0xFF111827);
  static const grey700 = Color(0xFF374151);
  static const grey600 = Color(0xFF4B5563);
  static const grey500 = Color(0xFF6B7280);
  static const grey400 = Color(0xFF9CA3AF);
  static const grey100 = Color(0xFFF3F4F6);
  static const grey50 = Color(0xFFF9FAFB);

  // Per-tab active colors (PWA bottom nav)
  static const tabHome = Color(0xFF2563EB);
  static const tabTasks = Color(0xFF10B981);
  static const tabScan = Color(0xFF7C3AED);
  static const tabCod = Color(0xFFF59E0B);
  static const tabProfile = Color(0xFF0EA5E9);

  // Dark-mode surfaces (deep navy, not neutral black, to keep the brand feel)
  static const darkScaffold = Color(0xFF0B1220);
  static const darkSurface = Color(0xFF152033);
  static const darkBorder = Color(0xFF26354F);
  static const darkTextStrong = Color(0xFFF1F5F9);
  static const darkTextMuted = Color(0xFF94A3B8);
  static const darkTextFaint = Color(0xFF64748B);

  // Radii — radiusMd softened 12→14 so the new subtle elevation reads gently
  // rather than boxy. radiusSm (buttons, chips, list-row ink) stays tight.
  static const radiusSm = 8.0;
  static const radiusMd = 14.0;
  static const radiusLg = 18.0;
  static const radiusFull = 999.0;

  // Spacing scale — one rhythm for every screen (gaps, paddings, section runs).
  static const space1 = 4.0;
  static const space2 = 8.0;
  static const space3 = 12.0;
  static const space4 = 16.0;
  static const space5 = 20.0;
  static const space6 = 24.0;

  // Card padding, nudged 16→18 so content breathes under the new elevation.
  static const cardPadding = 18.0;

  // Soft, brand-tinted elevation for LIGHT mode. Two layers (tight ambient +
  // wider key) give a gentle lift without looking heavy. Dark mode uses no
  // drop shadow — it reads muddy on dark surfaces — and leans on the border.
  static const lightShadow = <BoxShadow>[
    BoxShadow(color: Color(0x0D001F3F), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x14001F3F), blurRadius: 10, offset: Offset(0, 4)),
  ];
  static const noShadow = <BoxShadow>[];
}

/// Mode-aware semantic tokens for surfaces, borders and text, so widgets read
/// one source of truth instead of hardcoding light-only colors. Resolve with
/// `context.ez`.
@immutable
class EzzyTokens extends ThemeExtension<EzzyTokens> {
  const EzzyTokens({
    required this.scaffold,
    required this.surface,
    required this.surfaceBorder,
    required this.textStrong,
    required this.textMuted,
    required this.textFaint,
    required this.highlightBg,
    required this.shadow,
    required this.isDark,
  });

  final Color scaffold;
  final Color surface;
  final Color surfaceBorder;
  final Color textStrong; // headings / primary text (navy in light)
  final Color textMuted; // secondary text
  final Color textFaint; // timestamps, disabled, chevrons
  final Color highlightBg; // list-row highlight tint
  final List<BoxShadow> shadow; // card/surface elevation (empty in dark)
  final bool isDark;

  static const light = EzzyTokens(
    scaffold: EzzyColors.scaffold,
    surface: EzzyColors.surface,
    surfaceBorder: EzzyColors.border,
    textStrong: EzzyColors.navy,
    textMuted: EzzyColors.grey500,
    textFaint: EzzyColors.grey400,
    highlightBg: Color(0xFFFFFBEA),
    shadow: EzzyColors.lightShadow,
    isDark: false,
  );

  static const dark = EzzyTokens(
    scaffold: EzzyColors.darkScaffold,
    surface: EzzyColors.darkSurface,
    surfaceBorder: EzzyColors.darkBorder,
    textStrong: EzzyColors.darkTextStrong,
    textMuted: EzzyColors.darkTextMuted,
    textFaint: EzzyColors.darkTextFaint,
    highlightBg: Color(0xFF2A2410),
    shadow: EzzyColors.noShadow,
    isDark: true,
  );

  @override
  EzzyTokens copyWith({
    Color? scaffold,
    Color? surface,
    Color? surfaceBorder,
    Color? textStrong,
    Color? textMuted,
    Color? textFaint,
    Color? highlightBg,
    List<BoxShadow>? shadow,
    bool? isDark,
  }) =>
      EzzyTokens(
        scaffold: scaffold ?? this.scaffold,
        surface: surface ?? this.surface,
        surfaceBorder: surfaceBorder ?? this.surfaceBorder,
        textStrong: textStrong ?? this.textStrong,
        textMuted: textMuted ?? this.textMuted,
        textFaint: textFaint ?? this.textFaint,
        highlightBg: highlightBg ?? this.highlightBg,
        shadow: shadow ?? this.shadow,
        isDark: isDark ?? this.isDark,
      );

  @override
  EzzyTokens lerp(ThemeExtension<EzzyTokens>? other, double t) {
    if (other is! EzzyTokens) return this;
    return EzzyTokens(
      scaffold: Color.lerp(scaffold, other.scaffold, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceBorder: Color.lerp(surfaceBorder, other.surfaceBorder, t)!,
      textStrong: Color.lerp(textStrong, other.textStrong, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textFaint: Color.lerp(textFaint, other.textFaint, t)!,
      highlightBg: Color.lerp(highlightBg, other.highlightBg, t)!,
      shadow: t < 0.5 ? shadow : other.shadow,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

/// `context.ez` → the active [EzzyTokens]. Falls back to light if, in a bare
/// test harness, no theme registered the extension.
extension EzzyThemeX on BuildContext {
  EzzyTokens get ez => Theme.of(this).extension<EzzyTokens>() ?? EzzyTokens.light;
}

/// The app's semantic type scale. Sizes and weights live here once; call sites
/// read `Theme.of(context).textTheme.*` and set only `color` (from `context.ez`).
/// Number-bearing styles use tabular figures so digits don't jitter on refresh.
const _tnum = <FontFeature>[FontFeature.tabularFigures()];
TextTheme _textTheme() => const TextTheme(
      headlineMedium: TextStyle(
          fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5, fontFeatures: _tnum),
      titleLarge: TextStyle(
          fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4, fontFeatures: _tnum),
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.2),
      titleSmall: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      bodyMedium: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      bodySmall: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      labelMedium: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      labelSmall: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500),
    );

ThemeData _buildTheme(Brightness brightness, EzzyTokens tokens) {
  final isDark = brightness == Brightness.dark;
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: 'Inter',
    textTheme: _textTheme().apply(
      bodyColor: tokens.textStrong,
      displayColor: tokens.textStrong,
    ),
    colorScheme: ColorScheme.fromSeed(
      seedColor: EzzyColors.navy,
      brightness: brightness,
      primary: isDark ? Colors.white : EzzyColors.navy,
      onPrimary: isDark ? EzzyColors.navy : Colors.white,
      surface: tokens.surface,
      error: EzzyColors.danger,
    ),
    scaffoldBackgroundColor: tokens.scaffold,
    extensions: [tokens],
    appBarTheme: AppBarTheme(
      backgroundColor: tokens.surface,
      foregroundColor: tokens.textStrong,
      elevation: 0,
      scrolledUnderElevation: isDark ? 0 : 2,
      shadowColor: EzzyColors.navy.withValues(alpha: 0.18),
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: tokens.textStrong,
      ),
    ),
    cardTheme: CardThemeData(
      color: tokens.surface,
      // Light: a whisper of elevation; dark leans on the border instead.
      elevation: isDark ? 0 : 1,
      shadowColor: EzzyColors.navy.withValues(alpha: 0.22),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
        side: BorderSide(color: tokens.surfaceBorder),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: isDark ? EzzyColors.gold : EzzyColors.navy,
        foregroundColor: isDark ? EzzyColors.navy : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EzzyColors.radiusSm)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: tokens.surface,
      // Light: a soft lift separates the bar from content above it.
      elevation: isDark ? 0 : 3,
      shadowColor: EzzyColors.navy.withValues(alpha: 0.2),
      surfaceTintColor: Colors.transparent,
      indicatorColor: (isDark ? Colors.white : EzzyColors.navy).withValues(alpha: 0.12),
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
      ),
    ),
    dividerColor: tokens.surfaceBorder,
  );
}

// Getters (not top-level `final`s): a `final` is initialized once at startup
// and is NOT re-run by hot reload, so theme edits only appeared after a full
// restart. Built on access, they pick up edits on the next hot reload. They're
// read only when [EzzyApp] rebuilds (a theme-mode change), so recomputing is
// negligible.
ThemeData get ezzyTheme => _buildTheme(Brightness.light, EzzyTokens.light);
ThemeData get ezzyDarkTheme => _buildTheme(Brightness.dark, EzzyTokens.dark);
