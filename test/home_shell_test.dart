import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/services/location_service.dart';
import 'package:ezzy_delivery/services/push_service.dart';
import 'package:ezzy_delivery/services/contact/call_log_source.dart';
import 'package:ezzy_delivery/services/contact/contact_tracker.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';
import 'package:ezzy_delivery/state/duty_provider.dart';
import 'package:ezzy_delivery/state/home_provider.dart';
import 'package:ezzy_delivery/state/notifications_provider.dart';
import 'package:ezzy_delivery/state/profile_provider.dart';
import 'package:ezzy_delivery/screens/home_shell.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('HomeShell shows 5 tabs and switches on tap', (tester) async {
    final api = MockApiService();
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<ApiService>.value(value: api),
        ChangeNotifierProvider(create: (_) => OrdersProvider(api, OfflineQueue())),
        // On duty, so Tasks/Scan content shows (off duty they are gated).
        ChangeNotifierProvider(create: (_) => DutyProvider(LocationService(api))..onDuty = true),
        ChangeNotifierProvider(create: (_) => HomeProvider(api)),
        ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
        ChangeNotifierProvider(create: (_) => ProfileProvider(api)),
        Provider(create: (_) => PushService(api)),
        Provider<ContactTracker>(create: (_) => ContactTracker(source: _NoopSource(), isAndroid: false)),
      ],
      child: const MaterialApp(home: HomeShell()),
    ));
    // Let the first frame + post-frame lifecycle (fetch/load/push) resolve.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    // Five PWA-faithful tabs.
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);

    // Scan and COD are real screens now, not placeholders. The shell uses an
    // IndexedStack, so a tab's content is offstage (and skipped by finders)
    // until it is selected — select each, then assert its real content.
    expect(find.textContaining('coming soon'), findsNothing);

    await tester.tap(find.descendant(
        of: find.byType(NavigationBar), matching: find.text('Scan')));
    await tester.pump();
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 2);
    expect(find.text('Scan a pickup'), findsOneWidget);

    await tester.tap(find.descendant(
        of: find.byType(NavigationBar), matching: find.text('COD')));
    await tester.pump();
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 3);
    expect(find.text('COD In-Hand'), findsOneWidget);

    // Tapping the Profile tab switches the shell's selected index.
    await tester.tap(find.descendant(
        of: find.byType(NavigationBar), matching: find.text('Profile')));
    await tester.pump();
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 4);

    // Opening COD reloads the money figures: let that chain of calls finish.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    // Replace the tree so HomeShell.dispose cancels the auto-refresh timer.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}

class _NoopSource implements CallLogSource {
  @override
  Future<bool> ensureAccess() async => false;
  @override
  Future<List<RawCall>> outgoingSince(DateTime from) async => const [];
}
