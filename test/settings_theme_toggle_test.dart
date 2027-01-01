import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/state/profile_provider.dart';
import 'package:ezzy_delivery/state/theme_provider.dart';
import 'package:ezzy_delivery/theme.dart';
import 'package:ezzy_delivery/screens/settings_screen.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the Appearance toggle switches the theme to dark and persists it',
      (tester) async {
    final prefs = await SharedPreferences.getInstance();
    final theme = ThemeProvider(prefs)..load();
    final api = MockApiService();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ProfileProvider(api)),
          ChangeNotifierProvider.value(value: theme),
        ],
        child: MaterialApp(
          theme: ezzyTheme,
          darkTheme: ezzyDarkTheme,
          themeMode: theme.mode,
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(theme.mode, ThemeMode.system);

    await tester.ensureVisible(find.text('Dark'));
    await tester.pump();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(theme.mode, ThemeMode.dark);
    expect(prefs.getString('theme_mode'), 'dark');
  });
}
