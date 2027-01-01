import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/location_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/state/duty_provider.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';
import 'package:ezzy_delivery/widgets/task_detail_sheet.dart';

Order _order({Place? place, String? phone, GeoPoint? at}) => Order(
      id: 'ORD-1',
      recipientName: 'Alya',
      recipientPhone: phone,
      address: 'West Bay',
      city: 'Doha',
      zipCode: '38',
      deliveryWindow: const TimeWindow(),
      pickupAddress: 'Hub Street',
      pickupCity: 'Doha',
      pickupZipCode: '1',
      pickupWindow: const TimeWindow(),
      status: OrderStatus.inProgress,
      items: const [],
      dropoffPlace: place,
      pickupStore: const Store(name: 'Ezzy Store'),
      location: at,
    );

Future<void> _open(WidgetTester tester, Order order, {bool onDuty = false}) async {
  final api = MockApiService();
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => OrdersProvider(api, OfflineQueue())..orders = [order]),
      ChangeNotifierProvider(create: (_) => DutyProvider(LocationService(api))..onDuty = onDuty),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => TextButton(onPressed: () => showTaskDetail(ctx, order), child: const Text('open')),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('sheet shows customer, zone grid, pickup, Waze and lifecycle buttons', (tester) async {
    await _open(
      tester,
      _order(
        place: const Place(zone: '63', street: '320', building: '12', precision: 'exact'),
        phone: '55123456',
        at: const GeoPoint(25.3, 51.5),
      ),
      // On duty so the duty-gated Failed button reaches the failure dialog.
      onDuty: true,
    );
    expect(find.text('Alya'), findsOneWidget);
    expect(find.text('63'), findsOneWidget);
    expect(find.text('Ezzy Store'), findsOneWidget);
    expect(find.text('Waze'), findsOneWidget);
    expect(find.text('Delivered'), findsOneWidget);
    expect(find.text('Failed'), findsOneWidget);
    expect(find.byTooltip('Call customer'), findsOneWidget);
    expect(find.byTooltip('WhatsApp'), findsOneWidget);

    // Provider scope: tapping Failed reaches DutyProvider/OrdersProvider
    // without ProviderNotFound and opens the failure dialog.
    await tester.tap(find.text('Failed'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog).evaluate().isNotEmpty || find.byType(Dialog).evaluate().isNotEmpty, isTrue);
  });

  testWidgets('return-to-client order without phone hides Call/WhatsApp', (tester) async {
    await _open(tester, _order(place: const Place(zone: '10', isCustomer: false)), onDuty: true);
    expect(find.byTooltip('Call customer'), findsNothing);
    expect(find.byTooltip('WhatsApp'), findsNothing);
    expect(find.text('Waze'), findsNothing);
    expect(find.text('Delivered'), findsOneWidget);
  });

  testWidgets('sheet tracks the live order: status change updates buttons in place', (tester) async {
    final api = MockApiService();
    final orders = OrdersProvider(api, OfflineQueue());
    final order = _order(place: null).copyWith(status: OrderStatus.pending);
    orders.orders = [order];
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<OrdersProvider>.value(value: orders),
        // Delivery details only open while on duty.
        ChangeNotifierProvider(create: (_) => DutyProvider(LocationService(api))..onDuty = true),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(onPressed: () => showTaskDetail(ctx, order), child: const Text('open')),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Start Delivery'), findsOneWidget);

    orders.orders = [order.copyWith(status: OrderStatus.inProgress)];
    orders.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Start Delivery'), findsNothing);
    expect(find.text('Delivered'), findsOneWidget);

    orders.orders = [];
    orders.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.byType(TaskDetailSheet), findsNothing);
  });
}
