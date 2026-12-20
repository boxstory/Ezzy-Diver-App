import 'package:flutter/material.dart';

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

  // Radii
  static const radiusSm = 8.0;
  static const radiusMd = 12.0;
  static const radiusLg = 16.0;
  static const radiusFull = 999.0;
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
    required this.isDark,
  });

  final Color scaffold;
  final Color surface;
  final Color surfaceBorder;
  final Color textStrong; // headings / primary text (navy in light)
  final Color textMuted; // secondary text
  final Color textFaint; // timestamps, disabled, chevrons
  final Color highlightBg; // list-row highlight tint
  final bool isDark;

  static const light = EzzyTokens(
    scaffold: EzzyColors.scaffold,
    surface: EzzyColors.surface,
    surfaceBorder: EzzyColors.border,
    textStrong: EzzyColors.navy,
    textMuted: EzzyColors.grey500,
    textFaint: EzzyColors.grey400,
    highlightBg: Color(0xFFFFFBEA),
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
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

/// `context.ez` → the active [EzzyTokens]. Falls back to light if, in a bare
/// test harness, no theme registered the extension.
extension EzzyThemeX on BuildContext {
  EzzyTokens get ez => Theme.of(this).extension<EzzyTokens>() ?? EzzyTokens.light;
}

ThemeData _buildTheme(Brightness brightness, EzzyTokens tokens) {
  final isDark = brightness == Brightness.dark;
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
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
      scrolledUnderElevation: 1,
      surfaceTintColor: tokens.surface,
    ),
    cardTheme: CardThemeData(
      color: tokens.surface,
      elevation: 0,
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
      indicatorColor: (isDark ? Colors.white : EzzyColors.navy).withValues(alpha: 0.12),
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
      ),
    ),
    dividerColor: tokens.surfaceBorder,
  );
}

final ezzyTheme = _buildTheme(Brightness.light, EzzyTokens.light);
final ezzyDarkTheme = _buildTheme(Brightness.dark, EzzyTokens.dark);
