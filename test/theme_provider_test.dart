import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ezzy_delivery/state/theme_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('defaults to system when nothing is stored', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final p = ThemeProvider(prefs)..load();
    expect(p.mode, ThemeMode.system);
  });

  test('loads a stored mode', () async {
    SharedPreferences.setMockInitialValues({'theme_mode': 'dark'});
    final prefs = await SharedPreferences.getInstance();
    final p = ThemeProvider(prefs)..load();
    expect(p.mode, ThemeMode.dark);
  });

  test('setMode persists the choice and notifies listeners', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final p = ThemeProvider(prefs)..load();

    var notified = 0;
    p.addListener(() => notified++);

    await p.setMode(ThemeMode.light);

    expect(p.mode, ThemeMode.light);
    expect(notified, greaterThan(0));
    expect(prefs.getString('theme_mode'), 'light');

    // A fresh provider reading the same store sees the persisted value.
    final p2 = ThemeProvider(prefs)..load();
    expect(p2.mode, ThemeMode.light);
  });

  test('isDark reflects the explicit dark choice', () async {
    SharedPreferences.setMockInitialValues({'theme_mode': 'dark'});
    final prefs = await SharedPreferences.getInstance();
    final p = ThemeProvider(prefs)..load();
    expect(p.isDark, isTrue);
  });
}
