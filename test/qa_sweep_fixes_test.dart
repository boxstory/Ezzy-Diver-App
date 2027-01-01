import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/config.dart';
import 'package:ezzy_delivery/models/cod_pending.dart';
import 'package:ezzy_delivery/models/driver_profile.dart';
import 'package:ezzy_delivery/models/driver_stats.dart';
import 'package:ezzy_delivery/models/driver_work.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/screens/cod_reconcile_screen.dart';
import 'package:ezzy_delivery/screens/earnings_screen.dart';
import 'package:ezzy_delivery/screens/help_screen.dart';
import 'package:ezzy_delivery/screens/home_screen.dart';
import 'package:ezzy_delivery/screens/home_shell.dart';
import 'package:ezzy_delivery/screens/scan_screen.dart';
import 'package:ezzy_delivery/screens/tasks_screen.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/contact/call_log_source.dart';
import 'package:ezzy_delivery/services/contact/contact_tracker.dart';
import 'package:ezzy_delivery/services/location_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/services/push_service.dart';
import 'package:ezzy_delivery/state/duty_provider.dart';
import 'package:ezzy_delivery/state/earnings_provider.dart';
import 'package:ezzy_delivery/state/home_provider.dart';
import 'package:ezzy_delivery/state/notifications_provider.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';
import 'package:ezzy_delivery/state/profile_provider.dart';
import 'package:ezzy_delivery/theme.dart';
import 'package:ezzy_delivery/widgets/dialogs.dart';

const _noConnection = ApiException(ApiErrorKind.network, 'No connection');

class _Api extends MockApiService {
  bool down = false;
  int orderCalls = 0;
  final set = <String>[];
  CashSummary? cash;

  @override
  Future<CashSummary?> getCashSummary() async => cash;

  @override
  Future<CodPending> getPendingCod() async => CodPending.fromJson(const {'tasks': []});

  @override
  Future<OrdersPage> getOrders({DateTime? from, DateTime? to, String? cursor, int limit = 50}) {
    orderCalls++;
    if (down) throw _noConnection;
    return super.getOrders(from: from, to: to, cursor: cursor, limit: limit);
  }

  @override
  Future<DriverStats> getEarningsSummary({String period = 'week'}) async {
    if (down) throw _noConnection;
    return const DriverStats(
        totalLifetimeEarnings: '12345.50', codInHand: '6789.00', driverName: 'signin.name');
  }

  @override
  Future<DriverProfile> getProfile() {
    if (down) throw _noConnection;
    return super.getProfile();
  }

  @override
  Future<DriverProfile> setAvailability(String availability) {
    set.add(availability);
    return super.setAvailability(availability);
  }
}

class _NoCalls implements CallLogSource {
  @override
  Future<bool> ensureAccess() async => false;
  @override
  Future<List<RawCall>> outgoingSince(DateTime from) async => const [];
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

/// The colour a text is painted with, the inherited style included.
Color _painted(WidgetTester tester, Finder text) =>
    tester.widget<RichText>(find.descendant(of: text, matching: find.byType(RichText)).first).text.style!.color!;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late _Api api;
  late OrdersProvider orders;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Future<void> open(WidgetTester tester, Widget screen, {bool dark = false}) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    orders = OrdersProvider(api, OfflineQueue());
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<ApiService>.value(value: api),
        ChangeNotifierProvider.value(value: orders),
        ChangeNotifierProvider(create: (_) => DutyProvider(LocationService(api))..onDuty = true),
        ChangeNotifierProvider(create: (_) => HomeProvider(api)),
        ChangeNotifierProvider(create: (_) => EarningsProvider(api)),
        ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
        ChangeNotifierProvider(create: (_) => ProfileProvider(api)),
        Provider(create: (_) => PushService(api)),
        Provider<ContactTracker>(create: (_) => ContactTracker(source: _NoCalls(), isAndroid: false)),
      ],
      child: MaterialApp(theme: dark ? ezzyDarkTheme : ezzyTheme, home: screen),
    ));
    await settle(tester);
  }

  setUp(() => api = _Api());

  for (final dark in [true, false]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('the payment and refund boxes can be read in $mode mode', (tester) async {
      const order = Order(
        id: 'T1', recipientName: 'Alya', address: 'West Bay', city: 'Doha', zipCode: '38',
        deliveryWindow: TimeWindow(), pickupAddress: 'Hub', pickupCity: 'Doha', pickupZipCode: '1',
        pickupWindow: TimeWindow(), status: OrderStatus.inProgress, items: [],
        collect: Collect(amount: '250.00', cod: '230.00', fee: '20.00'),
        refund: Refund(amount: '40.00'),
      );
      await open(tester, const ProofDialogBody(order: order), dark: dark);
      for (final text in [
        'Payment', 'Collect QAR 250.00', 'incl. delivery fee QAR 20.00', 'Customer paid two ways',
        'Customer paid the delivery fee', 'Refund', 'Refund to customer: QAR 40.00',
      ]) {
        final found = find.text(text).last;
        final box = tester
            .widgetList<Container>(find.ancestor(of: found, matching: find.byType(Container)))
            .map((c) => c.decoration)
            .whereType<BoxDecoration>()
            .firstWhere((d) => d.color != null)
            .color!;
        expect(_contrast(_painted(tester, found), box), greaterThanOrEqualTo(4.5), reason: text);
      }
      final fill = tester
          .widgetList<InputDecorator>(find.byType(InputDecorator))
          .firstWhere((d) => d.decoration.labelText == 'Amount collected (QAR)')
          .decoration
          .fillColor!;
      final typed = tester.widget<EditableText>(find.byType(EditableText).first).style.color!;
      expect(_contrast(typed, fill), greaterThanOrEqualTo(4.5));
    });

    testWidgets('help and scan texts can be read in $mode mode', (tester) async {
      final surface = dark ? EzzyColors.darkSurface : EzzyColors.surface;
      await open(tester, const HelpScreen(), dark: dark);
      expect(_contrast(_painted(tester, find.textContaining('We are here 7 days')), surface),
          greaterThanOrEqualTo(4.5));
      expect(find.textContaining('v${AppConfig.version}'), findsOneWidget);
      await tester.tap(find.byType(ExpansionTile).first);
      await settle(tester);
      final answer = find.descendant(of: find.byType(ExpansionTile).first, matching: find.byType(Text)).last;
      expect(_contrast(_painted(tester, answer), surface), greaterThanOrEqualTo(4.5));

      await tester.pumpWidget(const SizedBox());
      await open(tester, const ScanScreen(), dark: dark);
      expect(_contrast(_painted(tester, find.textContaining('Enter an order code')), surface),
          greaterThanOrEqualTo(4.5));
    });
  }

  testWidgets('no connection: Retry can be read, and the bar goes by itself', (tester) async {
    await open(tester, const DefaultTabController(length: 3, child: TasksScreen()), dark: true);
    orders.startAutoRefresh();
    orders.fetch();
    await settle(tester);
    api.down = true;
    orders.fetch(silent: true);
    await settle(tester);
    expect(find.textContaining('No connection'), findsOneWidget);
    expect(_contrast(_painted(tester, find.text('Retry')), EzzyColors.warningLight), greaterThanOrEqualTo(4.5));

    api.down = false;
    await tester.pump(AppConfig.offlineRetryInterval);
    await settle(tester);
    expect(find.textContaining('No connection'), findsNothing);
    orders.stopAutoRefresh();
  });

  testWidgets('the quick retry stops with the auto refresh', (tester) async {
    await open(tester, const SizedBox());
    orders.startAutoRefresh();
    api.down = true;
    orders.fetch(silent: true);
    await settle(tester);
    orders.stopAutoRefresh();
    final calls = api.orderCalls;
    await tester.pump(const Duration(minutes: 2));
    expect(api.orderCalls, calls);
  });

  testWidgets('Back goes to Home first, then asks Android to leave the app', (tester) async {
    final pops = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'SystemNavigator.pop') pops.add(c);
      return null;
    });
    addTearDown(() =>
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await open(tester, const HomeShell());
    int tab() => tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Scan')));
    await tester.pump();
    expect(tab(), 2);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(tab(), 0);
    expect(pops, isEmpty);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(pops, hasLength(1));
    expect(find.byType(HomeShell), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('cash waiting for the office is not called settled', (tester) async {
    api.cash = CashSummary.fromJson(const {'handin': {}, 'submitted': '11452.00'});
    await open(tester, const CodReconcileScreen());
    expect(find.text('Waiting for the office'), findsOneWidget);
    expect(find.textContaining('QAR 11,452.00'), findsOneWidget);
    expect(find.text('All COD settled'), findsNothing);
  });

  testWidgets('nothing submitted and nothing held is settled', (tester) async {
    api.cash = CashSummary.fromJson(const {'handin': {}, 'submitted': '0.00'});
    await open(tester, const CodReconcileScreen());
    expect(find.text('All COD settled'), findsOneWidget);
  });

  for (final (handin, label) in [(<String, String>{}, 'View'), ({'7': '20.00'}, 'Submit cash')]) {
    testWidgets('the cash bar button says "$label"', (tester) async {
      api.cash = CashSummary.fromJson({
        'handin': handin,
        'notices': [
          {'kind': 'cash', 'urgent': true, 'title': 'Cash limit reached', 'body': ''}
        ],
      });
      await open(tester, const HomeScreen());
      expect(find.widgetWithText(FilledButton, label), findsOneWidget);
    });
  }

  testWidgets('after a start without connection, Retry also brings the name', (tester) async {
    api.down = true;
    await open(tester, const HomeScreen());
    expect(find.text('Could not load'), findsOneWidget);
    api.down = false;
    final name = (await tester.runAsync(api.getProfile))!.name.split(' ').first;
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(find.text('Hello, $name'), findsOneWidget);
  });

  testWidgets('earnings amounts have thousands separators', (tester) async {
    await open(tester, const EarningsScreen());
    expect(find.text('12,345.50'), findsOneWidget);
    expect(find.text('6,789.00 QAR'), findsOneWidget);
  });

  group('availability follows the duty switch', () {
    Future<ProfileProvider> at(String availability) async {
      await api.setAvailability(availability);
      api.set.clear();
      final p = ProfileProvider(api);
      await p.load();
      return p;
    }

    test('on duty ends Offline; off duty ends Available', () async {
      final p = await at('offline');
      await p.followDuty(true);
      expect(p.profile!.availability, 'available');
      await p.followDuty(false);
      expect(p.profile!.availability, 'offline');
    });

    test('a break or a running delivery is left alone', () async {
      for (final state in ['on_break', 'on_delivery', 'returning']) {
        final p = await at(state);
        await p.followDuty(true);
        await p.followDuty(false);
        expect(api.set, isEmpty, reason: state);
      }
    });
  });
}
