import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/main.dart';
import 'package:ezzy_delivery/screens/splash_screen.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/session_store.dart';
import 'package:ezzy_delivery/state/auth_provider.dart';
import 'package:ezzy_delivery/state/theme_provider.dart';
import 'package:ezzy_delivery/widgets/ezzy_logo.dart';

class _RestoringAuth extends AuthProvider {
  _RestoringAuth() : super(MockApiService(), SessionStore()) {
    isRestoring = true;
  }
  @override
  Future<void> restoreSession() async {/* stay in the restoring state */}
}

void main() {
  testWidgets('EzzySplash shows the brand logo and name', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: EzzySplash()));
    expect(find.byType(EzzyLogo), findsOneWidget);
    expect(find.text('EZZYGO Delivery'), findsOneWidget);
  });

  testWidgets('app restore state shows the branded splash, not a bare spinner',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: ThemeProvider(prefs)),
        ChangeNotifierProvider<AuthProvider>.value(value: _RestoringAuth()),
      ],
      child: const EzzyApp(),
    ));
    expect(find.byType(EzzySplash), findsOneWidget);
  });
}
