import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/services/session_store.dart';
import 'package:ezzy_delivery/services/location_service.dart';
import 'package:ezzy_delivery/services/push_service.dart';
import 'package:ezzy_delivery/state/profile_provider.dart';
import 'package:ezzy_delivery/state/theme_provider.dart';
import 'package:ezzy_delivery/state/notifications_provider.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';
import 'package:ezzy_delivery/state/duty_provider.dart';
import 'package:ezzy_delivery/state/auth_provider.dart';
import 'package:ezzy_delivery/screens/profile_screen.dart';
import 'package:ezzy_delivery/screens/settings_screen.dart';
import 'package:ezzy_delivery/screens/help_screen.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> settle(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    await t.pump();
  }

  testWidgets('ProfileScreen shows identity header, stats and menu', (tester) async {
    final api = MockApiService();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ProfileProvider(api)),
        ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
        ChangeNotifierProvider(create: (_) => DutyProvider(LocationService(api))),
      ],
      child: const MaterialApp(home: ProfileScreen()),
    ));
    await settle(tester);

    // Header and first cards are in the initial viewport.
    expect(find.text('Alex Ray'), findsOneWidget);
    expect(find.text('DRV1'), findsOneWidget);
    expect(find.text('Available'), findsOneWidget);
    expect(find.text('My Earnings'), findsOneWidget);
    // The avatar is a tappable "change photo" affordance (check before scrolling away).
    expect(find.byKey(const Key('avatar_tap')), findsOneWidget);
    // The lower cards are below the fold in the test viewport; a ListView does not
    // build off-screen children, so scroll each into view before asserting.
    await tester.scrollUntilVisible(find.text('Account Information'), 300);
    expect(find.text('Account Information'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Settings & Support'), 300);
    expect(find.text('Settings & Support'), findsOneWidget);
  });

  testWidgets('Logout with unsynced changes warns before logging out', (tester) async {
    final api = MockApiService();
    final orders = OrdersProvider(api, OfflineQueue())..pendingCount = 2;
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ProfileProvider(api)),
        ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
        ChangeNotifierProvider<OrdersProvider>.value(value: orders),
        ChangeNotifierProvider(create: (_) => DutyProvider(LocationService(api))),
        ChangeNotifierProvider(create: (_) => AuthProvider(api, SessionStore())),
        Provider(create: (_) => PushService(api)),
      ],
      child: const MaterialApp(home: ProfileScreen()),
    ));
    await settle(tester);

    await tester.tap(find.byTooltip('Logout'));
    await tester.pump();
    expect(find.text('Unsynced changes'), findsOneWidget);

    // Choosing to stay aborts logout — the driver and dialog remain.
    await tester.tap(find.text('Stay'));
    await tester.pump();
    expect(find.text('Unsynced changes'), findsNothing);
    expect(find.text('Alex Ray'), findsOneWidget);
  });

  testWidgets('SettingsScreen lists availability options and changes status', (tester) async {
    final api = MockApiService();
    final profile = ProfileProvider(api);
    final theme = ThemeProvider(await SharedPreferences.getInstance())..load();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ProfileProvider>.value(value: profile),
        ChangeNotifierProvider<ThemeProvider>.value(value: theme),
      ],
      child: const MaterialApp(home: SettingsScreen()),
    ));
    await settle(tester);

    expect(find.text('Availability Status'), findsOneWidget);
    for (final s in ['Available', 'On Delivery', 'On Break', 'Returning', 'Offline']) {
      expect(find.text(s), findsOneWidget);
    }
    expect(profile.profile?.availability, 'available');

    await tester.tap(find.text('On Break'));
    await settle(tester);
    expect(profile.profile?.availability, 'on_break');
  });

  testWidgets('HelpScreen shows contact channels and FAQ', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HelpScreen()));
    await tester.pump();

    expect(find.text('Contact Support'), findsOneWidget);
    expect(find.text('WhatsApp Support'), findsOneWidget);
    expect(find.text('support@ezzydelivery.qa'), findsOneWidget);
    expect(find.text('Frequently Asked Questions'), findsOneWidget);
    expect(find.text('How do I collect COD payments?'), findsOneWidget);
  });
}
