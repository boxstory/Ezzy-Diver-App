import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Holds the user's light/dark/system choice and persists it.
///
/// Backed by [SharedPreferences] so the choice survives restarts. The value is
/// stored as [ThemeMode.name] ('system' | 'light' | 'dark').
class ThemeProvider extends ChangeNotifier {
  ThemeProvider(this._prefs);

  static const _key = 'theme_mode';
  final SharedPreferences _prefs;

  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;

  /// True only for an explicit dark choice (not for system-dark).
  bool get isDark => _mode == ThemeMode.dark;

  /// Read the persisted choice. Safe to call once at startup.
  void load() {
    _mode = _parse(_prefs.getString(_key));
    notifyListeners();
  }

  /// Set and persist the mode, notifying listeners immediately.
  Future<void> setMode(ThemeMode m) async {
    if (m == _mode) return;
    _mode = m;
    notifyListeners();
    await _prefs.setString(_key, m.name);
  }

  static ThemeMode _parse(String? s) => switch (s) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
}
