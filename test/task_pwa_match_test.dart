import 'package:ezzy_delivery/widgets/parcel_return_card.dart';
import 'package:ezzy_delivery/models/driver_work.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/screens/scan_screen.dart';
import 'package:ezzy_delivery/models/task_filter.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';
import 'package:ezzy_delivery/widgets/task_card.dart';
import 'package:ezzy_delivery/widgets/task_filter_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One order as the server sends it, with the PWA's `card` facts.
Order pwaOrder({
  String id = 'DLT-1-AB946',
  String status = 'delivered',
  String taskStatus = 'delivered',
  String zone = '74',
  String name = 'Test Customer',
  bool paid = true,
  String due = '0.00',
}) =>
    Order.fromJson({
      'id': id,
      'status': status,
      'recipient': {'name': name, 'phone': '+97455500000'},
      'dropoff': {
        'address': 'Zone $zone, Building 43',
        'city': 'Test Area',
        'place': {'zone': zone, 'building': '43', 'area': 'Test Area', 'precision': 'by_staff', 'isCustomer': true},
      },
      'pickup': {
        'store': {'name': 'Test Store'}
      },
      'items': [
        {'name': 'Box', 'quantity': 2}
      ],
      'card': {
        'taskId': 7,
        'orderNumber': 'TST124-6006-AB946',
        'seller': 'Test Seller',
        'taskStatus': taskStatus,
        'date': '2026-09-21',
        'zoneName': 'Test Zone',
        'due': due,
        'onlinePaid': paid,
        'earnings': '10.00',
        'orderNote': 'Ring twice',
      },
    });

class _RefusingApi extends MockApiService {
  @override
  Future<void> takeJob(int taskId) async => throw const ApiException(ApiErrorKind.validation, 'Hand in your cash first');
}

class _ReturnsApi extends MockApiService {
  bool handedIn = false;
  @override
  Future<void> handInParcel(String id) async => handedIn = true;
  @override
  Future<List<ParcelReturn>> getParcelsToReturn() async =>
      [ParcelReturn(id: 'DLT-1', orderNumber: 'ORD-0014', returnTo: 'Test Store', handedIn: handedIn)];
}

Future<OrdersProvider> pumpCard(WidgetTester tester, Order order, {MockApiService? api}) async {
  tester.view.physicalSize = const Size(411, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final p = OrdersProvider(api ?? MockApiService(), OfflineQueue())..orders = [order];
  await tester.pumpWidget(ChangeNotifierProvider<OrdersProvider>.value(
    value: p,
    child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: TaskCard(order: order)))),
  ));
  return p;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('card shows what the PWA card shows, on a phone-width screen', (tester) async {
    await pumpCard(tester, pwaOrder());
    for (final text in [
      'DELIVERED', 'TST124-6006-AB946', 'Sep 21', 'Test Seller', 'Test Customer', 'Test Store', //
      '74', '43', 'Test Zone', 'Test Area', 'By Staff', 'Online Paid', 'QAR 10.00', 'Note', '2 items',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('an assigned job offers Accept and shows why it was refused', (tester) async {
    await pumpCard(tester, pwaOrder(status: 'pending', taskStatus: 'assigned', paid: false, due: '50.00'),
        api: _RefusingApi());
    expect(find.text('ASSIGNED'), findsOneWidget);
    expect(find.text('Collect QAR 50.00'), findsOneWidget);
    expect(find.text('Start'), findsNothing);
    await tester.tap(find.text('Accept'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Hand in your cash first'), findsOneWidget);
  });

  testWidgets('a parcel is handed in only after the driver confirms, then waits for staff', (tester) async {
    final api = _ReturnsApi();
    final p = OrdersProvider(api, OfflineQueue())..toReturn = await api.getParcelsToReturn();
    await tester.pumpWidget(ChangeNotifierProvider<OrdersProvider>.value(
      value: p,
      child: MaterialApp(
        home: Scaffold(
          body: Consumer<OrdersProvider>(builder: (_, o, __) => ParcelReturnCard(o.toReturn.single)),
        ),
      ),
    ));
    expect(find.text('ORD-0014'), findsOneWidget);
    await tester.tap(find.text('Hand in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not yet'));
    await tester.pumpAndSettle();
    expect(api.handedIn, isFalse);
    await tester.tap(find.text('Hand in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hand in').last);
    await tester.pumpAndSettle();
    expect(api.handedIn, isTrue);
    expect(find.text('Waiting for staff to scan it'), findsOneWidget);
    expect(find.text('Hand in'), findsNothing);
  });

  test('a label finds its parcel to bring back', () {
    const parcels = [ParcelReturn(id: 'DLT-1', orderNumber: 'ORD-0014')];
    expect(OrdersProvider.matchParcel('ord-0014', parcels)?.id, 'DLT-1');
    expect(OrdersProvider.matchParcel('EZZY ORD-0014 X', parcels)?.id, 'DLT-1');
    expect(OrdersProvider.matchParcel('ORD-0099', parcels), isNull);
    expect(OrdersProvider.matchParcel('14', parcels), isNull);
  });

  testWidgets('an accepted job offers Navigate and Start', (tester) async {
    await pumpCard(tester, pwaOrder(status: 'pending', taskStatus: 'accepted'));
    expect(find.text('Navigate'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Accept'), findsNothing);
  });

  test('a whole-day window shows the day, not midnight times', () {
    final w = TimeWindow(start: DateTime(2026, 9, 21), end: DateTime(2026, 9, 21, 23, 59, 59));
    expect(w.display(), 'Mon, Sep 21');
  });

  test('Assigned holds jobs to accept; Active holds the rest', () {
    final p = OrdersProvider(MockApiService(), OfflineQueue())
      ..orders = [
        pwaOrder(id: 'A-1', status: 'pending', taskStatus: 'assigned'),
        pwaOrder(id: 'A-2', status: 'pending', taskStatus: 'accepted'),
        pwaOrder(id: 'A-3', status: 'in_progress', taskStatus: 'picked_up'),
        pwaOrder(id: 'A-4'),
      ];
    expect(p.toAccept.map((o) => o.id), ['A-1']);
    expect(p.inHand.map((o) => o.id), ['A-2', 'A-3']);
    expect(p.completed.map((o) => o.id), ['A-4']);
  });

  test('card facts survive the offline cache', () {
    final o = Order.fromJson(pwaOrder().toJson());
    expect(o.toJson(), pwaOrder().toJson());
    expect(o.info!.date, DateTime(2026, 9, 21));
  });

  test('filters and sort follow the PWA', () {
    final orders = [
      pwaOrder(id: 'X-AB001', zone: '74', name: 'Alya'),
      pwaOrder(id: 'Y-AB003', zone: '39', name: 'Maryam'),
      pwaOrder(id: 'Z-AB002', zone: '55', name: 'Nasser', status: 'failed', taskStatus: 'failed'),
    ];
    List<String> ids(TaskFilter f) => [for (final o in f.apply(orders)) o.id];
    expect(ids(const TaskFilter()), ['Y-AB003', 'Z-AB002', 'X-AB001']);
    expect(ids(const TaskFilter(sort: 'zone')), ['Y-AB003', 'Z-AB002', 'X-AB001']);
    expect(ids(const TaskFilter(area: 'doha')), ['Y-AB003']);
    expect(ids(const TaskFilter(area: 'qatar')), ['Z-AB002', 'X-AB001']);
    expect(ids(const TaskFilter(zone: '55')), ['Z-AB002']);
    expect(ids(const TaskFilter(status: 'failed')), ['Z-AB002']);
    expect(ids(const TaskFilter(query: 'mary')), ['Y-AB003']);
    expect(ids(const TaskFilter(query: '5550')), hasLength(3));
    expect(TaskFilter.zonesIn(orders), ['39', '55', '74']);
  });

  testWidgets('a scanned label finds own orders by order number, then open jobs', (tester) async {
    final mine = pwaOrder(id: 'DLT-9', status: 'pending', taskStatus: 'accepted');
    final open = Order.fromJson({
      'id': 'DLT-OPEN',
      'recipient': {'name': 'Open Customer'},
      'card': {'taskId': 5, 'orderNumber': 'OPN1-22-AB777', 'taskStatus': 'pending'},
    });
    final p = OrdersProvider(MockApiService(), OfflineQueue())
      ..orders = [mine]
      ..openJobs = [OpenJob(taskId: 5, order: open)];
    Future<void> show(String code) => tester.pumpWidget(ChangeNotifierProvider<OrdersProvider>.value(
        value: p,
        child: MaterialApp(
            home: Scaffold(body: SingleChildScrollView(child: ScanResult(code, key: ValueKey(code)))))));

    await show('tst124-6006-ab946');
    expect(find.text('Start'), findsOneWidget);
    await show('EZZY:OPN1-22-AB777');
    expect(find.text('Take this job'), findsOneWidget);
    expect(OrdersProvider.matchCode('AB', [mine]), isNull);
    expect(OrdersProvider.matchCode('nothing-like-it', [mine, open]), isNull);
  });

  testWidgets('the search box filters by text', (tester) async {
    TaskFilter? got;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: TaskFilterBar(filter: const TaskFilter(), zones: const ['74'], onChanged: (f) => got = f))));
    await tester.tap(find.byIcon(Icons.search));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'alya');
    expect(got!.query, 'alya');
  });
}
