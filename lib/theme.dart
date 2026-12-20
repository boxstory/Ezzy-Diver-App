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

  // Radii
  static const radiusSm = 8.0;
  static const radiusMd = 12.0;
  static const radiusLg = 16.0;
  static const radiusFull = 999.0;
}

final ezzyTheme = ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(
    seedColor: EzzyColors.navy,
    primary: EzzyColors.navy,
    onPrimary: Colors.white,
    error: EzzyColors.danger,
  ),
  scaffoldBackgroundColor: EzzyColors.scaffold,
  appBarTheme: const AppBarTheme(
    backgroundColor: Colors.white,
    foregroundColor: EzzyColors.navy,
    elevation: 0,
    scrolledUnderElevation: 1,
    surfaceTintColor: Colors.white,
  ),
  cardTheme: CardThemeData(
    color: Colors.white,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
      side: const BorderSide(color: EzzyColors.border),
    ),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: EzzyColors.navy,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EzzyColors.radiusSm)),
    ),
  ),
  navigationBarTheme: NavigationBarThemeData(
    backgroundColor: Colors.white,
    indicatorColor: EzzyColors.navy.withValues(alpha: 0.08),
    labelTextStyle: WidgetStateProperty.all(
      const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
    ),
  ),
);
