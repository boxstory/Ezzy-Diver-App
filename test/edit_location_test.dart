import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/services/location_service.dart';
import 'package:ezzy_delivery/state/duty_provider.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';
import 'package:ezzy_delivery/widgets/edit_loc_form.dart';
import 'package:ezzy_delivery/widgets/task_detail_sheet.dart';

class _OfflineApi extends MockApiService {
  @override
  Future<Order> editOrderLocation(String orderId,
          {double? lat, double? lng, String? zone, String? street, String? building, String? unit}) async =>
      throw const ApiException(ApiErrorKind.network, 'offline');
}

class _SpyApi extends MockApiService {
  Map<String, Object?>? call;
  @override
  Future<Order> editOrderLocation(String orderId,
      {double? lat, double? lng, String? zone, String? street, String? building, String? unit}) {
    call = {'id': orderId, 'lat': lat, 'lng': lng, 'zone': zone, 'street': street, 'building': building, 'unit': unit};
    return super.editOrderLocation(orderId, zone: zone);
  }
}

class _SpyOrders extends OrdersProvider {
  _SpyOrders(super.api, super.queue);
  final calls = <Map<String, Object?>>[];
  @override
  Future<void> editLocation(String id,
      {double? lat, double? lng, String? zone, String? street, String? building, String? unit}) async {
    calls.add({'id': id, 'zone': zone, 'street': street, 'building': building, 'unit': unit, 'lat': lat, 'lng': lng});
  }
}

Order _ord(bool isCustomer, {OrderStatus status = OrderStatus.inProgress}) => Order(
      id: 'ORD-1',
      recipientName: 'Alya',
      address: 'West Bay',
      city: 'Doha',
      zipCode: '38',
      deliveryWindow: const TimeWindow(),
      pickupAddress: 'Hub Street',
      pickupCity: 'Doha',
      pickupZipCode: '1',
      pickupWindow: const TimeWindow(),
      status: status,
      items: const [],
      dropoffPlace: Place(zone: '10', isCustomer: isCustomer),
    );

class _NoFixDuty extends DutyProvider {
  _NoFixDuty(super.location, {this.fix});
  final GeoPoint? fix;
  @override
  Future<GeoPoint?> locationFix() async => fix;
}

Future<_SpyOrders> _openSheet(WidgetTester tester, Order order, {DutyProvider? duty}) async {
  final api = MockApiService();
  final spy = _SpyOrders(api, OfflineQueue())..orders = [order];
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<OrdersProvider>.value(value: spy),
      // Delivery details only open while on duty.
      ChangeNotifierProvider<DutyProvider>(create: (_) => (duty ?? DutyProvider(LocationService(api)))..onDuty = true),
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
  return spy;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('MockApiService.editOrderLocation flips precision to by_driver', () async {
    final api = MockApiService();
    final id = (await api.getOrders()).orders.first.id;
    final o = await api.editOrderLocation(id, zone: '74', building: '43');
    expect(o.dropoffPlace!.precision, 'by_driver');
    expect(o.dropoffPlace!.zone, '74');
    expect(o.dropoffPlace!.building, '43');
  });

  test('OrdersProvider.editLocation offline queues exactly one edit_location action', () async {
    final queue = OfflineQueue();
    final p = OrdersProvider(_OfflineApi(), queue);
    await p.fetch();
    final id = p.orders.first.id;
    final before = p.pendingCount;
    await p.editLocation(id, zone: '74', building: '43');
    final items = await queue.items();
    expect(items.where((a) => a.type == 'edit_location'), hasLength(1));
    expect(p.pendingCount, before + 1);
    expect(p.orders.firstWhere((o) => o.id == id).dropoffPlace!.precision, 'by_driver');
  });

  test('PendingAction edit_location dispatches to editOrderLocation', () async {
    final api = _SpyApi();
    final id = (await api.getOrders()).orders.first.id;
    await PendingAction('a1', id, 'edit_location',
        {'lat': 25.3, 'lng': 51.5, 'zone': '74', 'street': '5', 'building': '43', 'unit': null},
        DateTime.now()).run(api);
    expect(api.call, {'id': id, 'lat': 25.3, 'lng': 51.5, 'zone': '74', 'street': '5', 'building': '43', 'unit': null});
  });

  testWidgets('Edit Loc form submits zone/building via editLocation', (tester) async {
    final spy = await _openSheet(tester, _ord(true));
    await tester.tap(find.text('Edit Loc'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Zone'), '74');
    await tester.enterText(find.widgetWithText(TextFormField, 'Building'), '43');
    // A provider-driven sheet rebuild must not wipe the form's typed state.
    spy.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('74'), findsOneWidget);
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(spy.calls, hasLength(1));
    expect(spy.calls.single['id'], 'ORD-1');
    expect(spy.calls.single['zone'], '74');
    expect(spy.calls.single['building'], '43');
    expect(spy.calls.single['street'], isNull);
    expect(spy.calls.single['lat'], isNull);
    expect(find.text('Submit'), findsNothing);
  });

  testWidgets('Edit Loc empty submit is blocked client-side with an inline message', (tester) async {
    final spy = await _openSheet(tester, _ord(true));
    await tester.tap(find.text('Edit Loc'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Zone'), '');
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(spy.calls, isEmpty);
    expect(find.descendant(of: find.byType(EditLocForm), matching: find.text('Enter at least one field to save')),
        findsOneWidget);
    expect(find.text('Submit'), findsOneWidget); // form stays open
    // Editing a field clears the message.
    await tester.enterText(find.widgetWithText(TextFormField, 'Zone'), '7');
    await tester.pump();
    expect(find.text('Enter at least one field to save'), findsNothing);
  });

  testWidgets('Edit Loc GPS-only submit (all text blank) is allowed', (tester) async {
    final spy = await _openSheet(tester, _ord(true),
        duty: _NoFixDuty(LocationService(MockApiService()), fix: const GeoPoint(25.3, 51.5)));
    await tester.tap(find.text('Edit Loc'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Zone'), '');
    await tester.tap(find.text('Use my GPS'));
    await tester.pumpAndSettle();
    expect(find.text('GPS captured'), findsOneWidget);
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(spy.calls, hasLength(1));
    expect(spy.calls.single['lat'], 25.3);
    expect(spy.calls.single['lng'], 51.5);
    expect(spy.calls.single['zone'], isNull);
    expect(spy.calls.single['street'], isNull);
    expect(spy.calls.single['building'], isNull);
    expect(spy.calls.single['unit'], isNull);
    expect(find.text('Submit'), findsNothing);
  });

  testWidgets('Edit Loc GPS failure shows an inline error inside the form, not a SnackBar', (tester) async {
    final spy = await _openSheet(tester, _ord(true), duty: _NoFixDuty(LocationService(MockApiService())));
    expect(spy.calls, isEmpty);
    await tester.tap(find.text('Edit Loc'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use my GPS'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(EditLocForm), matching: find.text('Could not get a GPS fix')),
        findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    // Retrying clears then re-sets; editing a field clears it.
    await tester.enterText(find.widgetWithText(TextFormField, 'Zone'), '8');
    await tester.pump();
    expect(find.text('Could not get a GPS fix'), findsNothing);
  });

  testWidgets('Edit Loc button is absent for non-customer stops', (tester) async {
    await _openSheet(tester, _ord(false));
    expect(find.byType(TaskDetailSheet), findsOneWidget);
    expect(find.text('Edit Loc'), findsNothing);
  });

  for (final status in [OrderStatus.delivered, OrderStatus.failed]) {
    testWidgets('Edit Loc and AI Parse are absent on a ${status.wire} order', (tester) async {
      await _openSheet(tester, _ord(true, status: status));
      expect(find.byType(TaskDetailSheet), findsOneWidget);
      expect(find.text('Edit Loc'), findsNothing);
      expect(find.text('AI Parse'), findsNothing);
    });
  }
}
