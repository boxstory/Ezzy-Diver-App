import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/session_store.dart';
import 'package:ezzy_delivery/state/auth_provider.dart';
import 'package:ezzy_delivery/screens/login_screen.dart';
import 'package:ezzy_delivery/theme.dart';

class _SpyAuth extends AuthProvider {
  _SpyAuth() : super(MockApiService(), SessionStore());
  final calls = <List<String>>[];
  @override
  Future<void> login(String email, String password) async {
    calls.add([email, password]);
  }
}

class _ErrAuth extends AuthProvider {
  _ErrAuth() : super(MockApiService(), SessionStore()) {
    error = 'Invalid email or password';
  }
}

class _FakeLauncher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  final launched = <String>[];
  @override
  final LinkDelegate? linkDelegate = null;
  @override
  Future<bool> canLaunch(String url) async => true;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return true;
  }
}

Widget wrap(AuthProvider auth) => ChangeNotifierProvider<AuthProvider>.value(
      value: auth,
      child: const MaterialApp(home: LoginScreen()),
    );

void main() {
  testWidgets('the field reads "Email or username" and accepts a username with no @',
      (tester) async {
    final auth = _SpyAuth();
    await tester.pumpWidget(wrap(auth));
    expect(find.widgetWithText(TextFormField, 'Email or username'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Email or username'), 'driver1');
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'secret');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
    await tester.pump();

    expect(auth.calls, [
      ['driver1', 'secret']
    ]);
  });

  testWidgets('the error text uses the danger token (not raw red), legible in dark mode',
      (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
      value: _ErrAuth(),
      child: MaterialApp(theme: ezzyDarkTheme, home: const LoginScreen()),
    ));
    final err = tester.widget<Text>(find.text('Invalid email or password'));
    expect(err.style!.color, EzzyColors.danger);
  });

  testWidgets('Forgot password launches the reset URL', (tester) async {
    final launcher = _FakeLauncher();
    UrlLauncherPlatform.instance = launcher;

    await tester.pumpWidget(wrap(_SpyAuth()));
    final forgot = find.text('Forgot password?');
    expect(forgot, findsOneWidget);
    await tester.tap(forgot);
    await tester.pump();

    expect(launcher.launched, contains('https://ezzydelivery.qa/password/reset/request/'));
  });
}
