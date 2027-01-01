import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/models/order.dart';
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
import 'package:ezzy_delivery/widgets/task_detail_sheet.dart';

// Markers that tell the three off-duty UI states apart.
const _gateText = 'Tasks and Scan are locked until you go on duty.';
const _bannerText = "You're off duty — deliveries are locked. Go on duty to continue.";

Future<void> _pumpShell(WidgetTester tester) async {
  final api = MockApiService();
  await tester.pumpWidget(MultiProvider(
    providers: [
      Provider<ApiService>.value(value: api),
      ChangeNotifierProvider(create: (_) => OrdersProvider(api, OfflineQueue())),
      // Off duty (the default): the gate/banner policy is what we assert.
      ChangeNotifierProvider(create: (_) => DutyProvider(LocationService(api))),
      ChangeNotifierProvider(create: (_) => HomeProvider(api)),
      ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
      ChangeNotifierProvider(create: (_) => ProfileProvider(api)),
      Provider(create: (_) => PushService(api)),
      Provider<ContactTracker>(create: (_) => ContactTracker(source: _NoopSource(), isAndroid: false)),
    ],
    child: const MaterialApp(home: HomeShell()),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump();
}

Future<void> _tapTab(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(label)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('off duty: Tasks and Scan show the full-screen gate', (tester) async {
    await _pumpShell(tester);

    // Start on Home: banner, not the gate.
    expect(find.text(_bannerText), findsOneWidget);
    expect(find.text(_gateText), findsNothing);

    // Tasks is gated.
    await _tapTab(tester, 'Tasks');
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);
    expect(find.text(_gateText), findsOneWidget);
    expect(find.text(_bannerText), findsNothing);

    // Scan is gated too.
    await _tapTab(tester, 'Scan');
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 2);
    expect(find.text(_gateText), findsOneWidget);
    expect(find.text('Scan a pickup'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('off duty: Home and COD keep the banner, Profile is clean', (tester) async {
    await _pumpShell(tester);

    // Home: banner, no gate.
    expect(find.text(_bannerText), findsOneWidget);
    expect(find.text(_gateText), findsNothing);

    // COD stays usable with the banner.
    await _tapTab(tester, 'COD');
    expect(find.text(_bannerText), findsOneWidget);
    expect(find.text(_gateText), findsNothing);
    expect(find.text('COD In-Hand'), findsOneWidget);

    // Profile: neither banner nor gate.
    await _tapTab(tester, 'Profile');
    expect(find.text(_bannerText), findsNothing);
    expect(find.text(_gateText), findsNothing);

    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('off duty: showTaskDetail does not open the sheet', (tester) async {
    final api = MockApiService();
    final duty = DutyProvider(LocationService(api)); // off duty
    late BuildContext ctx;
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<DutyProvider>.value(value: duty),
      ],
      child: MaterialApp(home: Builder(builder: (c) {
        ctx = c;
        return const Scaffold(body: SizedBox());
      })),
    ));

    showTaskDetail(ctx, _order());
    await tester.pump();

    expect(find.byType(TaskDetailSheet), findsNothing);
    // The block notice shows (it now carries a one-tap "Go on duty" action too,
    // so match the message text specifically).
    expect(find.text('Go on duty to open delivery details.'), findsOneWidget);
  });

  testWidgets('on duty: showTaskDetail is not blocked (no "go on duty" notice)', (tester) async {
    final api = MockApiService();
    final duty = DutyProvider(LocationService(api))..onDuty = true;
    late BuildContext ctx;
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<ApiService>.value(value: api),
        ChangeNotifierProvider<DutyProvider>.value(value: duty),
        ChangeNotifierProvider(create: (_) => OrdersProvider(api, OfflineQueue())),
      ],
      child: MaterialApp(home: Builder(builder: (c) {
        ctx = c;
        return const Scaffold(body: SizedBox());
      })),
    ));

    showTaskDetail(ctx, _order());
    await tester.pump();

    // The on-duty branch must NOT short-circuit with the block notice; the sheet
    // itself is exercised by the COD/task-card tests.
    expect(find.textContaining('Go on duty to open delivery details'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}

Order _order() => Order(
      id: 'ORD-1',
      recipientName: 'Alya',
      address: 'West Bay, Doha',
      city: 'Doha',
      zipCode: '38',
      deliveryWindow: const TimeWindow(),
      pickupAddress: 'Hub',
      pickupCity: 'Doha',
      pickupZipCode: '1',
      pickupWindow: const TimeWindow(),
      status: OrderStatus.inProgress,
      items: const [],
    );

class _NoopSource implements CallLogSource {
  @override
  Future<bool> ensureAccess() async => false;
  @override
  Future<List<RawCall>> outgoingSince(DateTime from) async => const [];
}
