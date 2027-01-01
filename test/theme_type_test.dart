import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/theme.dart';

void main() {
  bool hasTnum(TextStyle? s) =>
      s?.fontFeatures?.any((f) => f.feature == 'tnum') ?? false;

  test('theme defines the Inter type scale', () {
    final theme = ezzyTheme;
    expect(theme.textTheme.headlineMedium!.fontSize, 24);
    expect(theme.textTheme.headlineMedium!.fontWeight, FontWeight.w800);
    expect(theme.textTheme.titleLarge!.fontSize, 20);
    expect(theme.textTheme.titleLarge!.fontWeight, FontWeight.w800);
    expect(theme.textTheme.titleSmall!.fontSize, 15);
    expect(theme.textTheme.titleSmall!.fontWeight, FontWeight.w700);
  });

  test('hero/number styles use tabular figures', () {
    final theme = ezzyTheme;
    expect(hasTnum(theme.textTheme.titleLarge), isTrue);
    expect(hasTnum(theme.textTheme.headlineMedium), isTrue);
  });

  test('dark theme carries the same type scale', () {
    final dark = ezzyDarkTheme;
    expect(dark.textTheme.titleLarge!.fontSize, 20);
    expect(hasTnum(dark.textTheme.titleLarge), isTrue);
  });
}
