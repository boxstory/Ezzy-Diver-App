import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:ezzy_delivery/config.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/google_auth.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/session_store.dart';
import 'package:ezzy_delivery/services/update_service.dart';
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

class _FakeUpdates extends UpdateService {
  _FakeUpdates(this.result);
  final Future<UpdateInfo?> Function() result;
  @override
  Future<UpdateInfo?> checkForUpdate({String currentVersion = ''}) => result();
}

class _FakeGoogle extends GoogleAuth {
  _FakeGoogle(this.token);
  final String? token;
  @override
  Future<GoogleGrant?> authorize() async => token == null ? null : GoogleGrant(token!, 'ver');
}

class _GoogleApi extends MockApiService {
  final tokens = <String>[];
  @override
  Future<AuthSession> loginWithGoogle(GoogleGrant grant) async {
    tokens.add(grant.code);
    throw const ApiException(ApiErrorKind.forbidden, 'No account is linked to this Google account.',
        statusCode: 403);
  }
}

Widget wrap(AuthProvider auth, {UpdateService? updates, GoogleAuth? google}) => ChangeNotifierProvider<AuthProvider>.value(
      value: auth,
      child: MaterialApp(home: LoginScreen(updates: updates, google: google, showGoogle: google != null)),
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

  testWidgets('the eye icon shows and hides the password, keeping the text', (tester) async {
    await tester.pumpWidget(wrap(_SpyAuth()));
    final field = find.widgetWithText(TextFormField, 'Password');
    EditableText editable() => tester.widget<EditableText>(
        find.descendant(of: field, matching: find.byType(EditableText)));

    await tester.enterText(field, 'secret');
    expect(editable().obscureText, isTrue);

    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(editable().obscureText, isFalse);
    expect(editable().controller.text, 'secret');

    await tester.tap(find.byTooltip('Hide password'));
    await tester.pump();
    expect(editable().obscureText, isTrue);
  });

  testWidgets('a newer version shows an Update button that opens the update dialog',
      (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(_SpyAuth(),
        updates: _FakeUpdates(() async =>
            const UpdateInfo(version: '9.0.0', apkUrl: 'https://example.com/a.apk', notes: ''))));
    await tester.pump();
    expect(find.text('New version 9.0.0 is available'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Update'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsOneWidget);
    expect(find.text('Download & install'), findsOneWidget);
  });

  testWidgets('no update notice when up to date or when the check fails', (tester) async {
    for (final result in <Future<UpdateInfo?> Function()>[
      () async => null,
      () async => throw Exception('offline'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(wrap(_SpyAuth(), updates: _FakeUpdates(result)));
      await tester.pump();
      expect(find.widgetWithText(FilledButton, 'Update'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Sign In'), findsOneWidget);
    }
  });

  testWidgets('the footer shows the version under the copyright and opens the social links',
      (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final launcher = _FakeLauncher();
    UrlLauncherPlatform.instance = launcher;
    await tester.pumpWidget(wrap(_SpyAuth()));

    final copyright = find.textContaining('EZZY GO DELIVERY W.L.L');
    final version = find.text('Version ${AppConfig.version}');
    expect(tester.getTopLeft(version).dy, greaterThan(tester.getTopLeft(copyright).dy));

    for (final name in ['Facebook', 'Instagram', 'LinkedIn', 'Google Maps']) {
      await tester.ensureVisible(find.byTooltip(name));
      await tester.tap(find.byTooltip(name));
      await tester.pump();
    }
    expect(launcher.launched, [
      contains('facebook.com/ezzydelivery.qa'),
      contains('instagram.com/ezzydelivery.qa'),
      'https://www.linkedin.com/company/ezzydelivery',
      contains('google.com/maps'),
    ]);
  });

  testWidgets('Continue with Google sends the code and shows why the server refused it',
      (tester) async {
    final api = _GoogleApi();
    await tester.pumpWidget(wrap(AuthProvider(api, SessionStore()), google: _FakeGoogle('tok')));
    await tester.tap(find.text('Continue with Google'));
    await tester.pump();
    await tester.pump();
    expect(api.tokens, ['tok']);
    expect(find.text('No account is linked to this Google account.'), findsOneWidget);
  });

  testWidgets('closing the Google page leaves the screen ready, with no error', (tester) async {
    final api = _GoogleApi();
    final auth = AuthProvider(api, SessionStore());
    await tester.pumpWidget(wrap(auth, google: _FakeGoogle(null)));
    await tester.tap(find.text('Continue with Google'));
    await tester.pump();
    expect(api.tokens, isEmpty);
    expect(auth.error, isNull);
    expect(auth.isLoading, isFalse);
  });

  testWidgets('the Google button is hidden until it is switched on', (tester) async {
    await tester.pumpWidget(wrap(_SpyAuth()));
    expect(find.text('Continue with Google'), findsNothing);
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
