import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/screens/home_shell.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/contact/call_log_source.dart';
import 'package:ezzy_delivery/services/contact/contact_tracker.dart';
import 'package:ezzy_delivery/services/location_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/services/push_service.dart';
import 'package:ezzy_delivery/services/session_store.dart';
import 'package:ezzy_delivery/state/auth_provider.dart';
import 'package:ezzy_delivery/state/duty_provider.dart';
import 'package:ezzy_delivery/state/home_provider.dart';
import 'package:ezzy_delivery/state/notifications_provider.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';
import 'package:ezzy_delivery/state/profile_provider.dart';

/// The shell signs an untouched, open app out after 30 minutes. A touch
/// anywhere in the app counts, including on pages and sheets opened over it.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<AuthProvider> openShell(WidgetTester tester) async {
    final api = MockApiService();
    final auth = AuthProvider(api, SessionStore())
      ..user = const User(id: '1', name: 'A', email: 'a@x.qa', role: 'driver');
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<ApiService>.value(value: api),
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider(create: (_) => OrdersProvider(api, OfflineQueue())),
        ChangeNotifierProvider(create: (_) => DutyProvider(LocationService(api))),
        ChangeNotifierProvider(create: (_) => HomeProvider(api)),
        ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
        ChangeNotifierProvider(create: (_) => ProfileProvider(api)),
        Provider(create: (_) => PushService(api)),
        Provider<ContactTracker>(create: (_) => ContactTracker(source: _NoopSource(), isAndroid: false)),
      ],
      child: MaterialApp(
        home: Consumer<AuthProvider>(
          builder: (_, a, __) => a.user == null ? const Text('login') : const HomeShell(),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    return auth;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  Future<void> wait(WidgetTester tester, Duration d) async {
    await tester.pump(d);
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('30 minutes without a touch signs the driver out', (tester) async {
    final auth = await openShell(tester);
    await wait(tester, const Duration(minutes: 29));
    expect(auth.user, isNotNull);
    await wait(tester, const Duration(minutes: 2));
    expect(auth.user, isNull);
    await close(tester);
  });

  testWidgets('a touch on a page opened over the shell restarts the countdown', (tester) async {
    final auth = await openShell(tester);
    Navigator.of(tester.element(find.byType(HomeShell))).push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Center(child: Text('pushed page')))));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    await wait(tester, const Duration(minutes: 20));
    await tester.tap(find.text('pushed page'));
    await wait(tester, const Duration(minutes: 20));
    expect(auth.user, isNotNull, reason: 'only 20 minutes since the last touch');

    await wait(tester, const Duration(minutes: 11));
    expect(auth.user, isNull, reason: 'over 30 minutes since the last touch');
    await close(tester);
  });

  testWidgets('the idle logout closes pages opened over the shell', (tester) async {
    final auth = await openShell(tester);
    Navigator.of(tester.element(find.byType(HomeShell))).push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('customer details'))));
    await wait(tester, const Duration(minutes: 31));
    await tester.pump(const Duration(seconds: 1));
    expect(auth.user, isNull);
    expect(find.text('customer details'), findsNothing);
    expect(find.text('login'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a rejected session closes a page and the dialog on top of it', (tester) async {
    final auth = await openShell(tester);
    final nav = Navigator.of(tester.element(find.byType(HomeShell)));
    nav.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('customer details'))));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    showDialog<void>(context: nav.context, builder: (_) => const AlertDialog(title: Text('confirm')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('confirm'), findsOneWidget);

    auth.handleExpiredSession();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('confirm'), findsNothing);
    expect(find.text('customer details'), findsNothing);
    expect(find.text('login'), findsOneWidget);
    await close(tester);
  });
}

class _NoopSource implements CallLogSource {
  @override
  Future<bool> ensureAccess() async => false;
  @override
  Future<List<RawCall>> outgoingSince(DateTime from) async => const [];
}
