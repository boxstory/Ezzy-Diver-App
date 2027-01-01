import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/location_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/state/duty_provider.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';
import 'package:ezzy_delivery/widgets/ai_parse_flow.dart';
import 'package:ezzy_delivery/widgets/task_detail_sheet.dart';
import 'package:ezzy_delivery/models/parsed_address.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';

void main() {
  group('AI Parse flow', aiParseTests);
  test('mock parseOrderAddress extracts zone and building', () async {
    final p = await MockApiService().parseOrderAddress('x', 'zone 74 building 43');
    expect(p.zone, '74');
    expect(p.building, '43');
    expect(p.confidence, isNotNull);
  });

  test('ParsedAddress.fromJson maps all fields', () {
    final p = ParsedAddress.fromJson(
        {'zone': '74', 'building': '43', 'area': 'West Bay', 'confidence': 0.82});
    expect(p.zone, '74');
    expect(p.building, '43');
    expect(p.area, 'West Bay');
    expect(p.confidence, 0.82);
    expect(p.street, isNull);
  });

  test('ParsedAddress.fromJson tolerates numeric parts and empty map', () {
    expect(ParsedAddress.fromJson({'zone': 74}).zone, '74');
    final e = ParsedAddress.fromJson({});
    expect(e.zone, isNull);
    expect(e.street, isNull);
    expect(e.building, isNull);
    expect(e.unit, isNull);
    expect(e.area, isNull);
    expect(e.confidence, isNull);
  });
}

class _ParseApi extends MockApiService {
  _ParseApi({this.fail = false});
  final bool fail;
  String? lastText;
  @override
  Future<ParsedAddress> parseOrderAddress(String orderId, String text) async {
    lastText = text;
    if (fail) throw const ApiException(ApiErrorKind.rateLimited, 'Too many parses, wait a minute.');
    return const ParsedAddress(zone: '74', street: '5', building: '43', unit: 'A', confidence: 0.82);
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

Order _ord(bool isCustomer) => Order(
      id: 'ORD-1',
      recipientName: 'Alya',
      address: 'West Bay z74 b43',
      city: 'Doha',
      zipCode: '38',
      deliveryWindow: const TimeWindow(),
      pickupAddress: 'Hub Street',
      pickupCity: 'Doha',
      pickupZipCode: '1',
      pickupWindow: const TimeWindow(),
      status: OrderStatus.inProgress,
      items: const [],
      dropoffPlace: Place(zone: '10', isCustomer: isCustomer),
    );

Future<_SpyOrders> _openSheet(WidgetTester tester, ApiService api, Order order) async {
  final spy = _SpyOrders(api, OfflineQueue())..orders = [order];
  await tester.pumpWidget(MultiProvider(
    providers: [
      Provider<ApiService>.value(value: api),
      ChangeNotifierProvider<OrdersProvider>.value(value: spy),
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
  return spy;
}

void aiParseTests() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('AI Parse: parse then Confirm calls editLocation with parsed parts', (tester) async {
    final api = _ParseApi();
    final spy = await _openSheet(tester, api, _ord(true));
    await tester.tap(find.text('AI Parse'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'West Bay z74 b43'), findsOneWidget);
    await tester.tap(find.text('Parse'));
    await tester.pumpAndSettle();
    expect(api.lastText, 'West Bay z74 b43');
    expect(find.text('74'), findsWidgets);
    expect(find.text('43'), findsOneWidget);
    expect(spy.calls, isEmpty);
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(spy.calls, hasLength(1));
    expect(spy.calls.single['id'], 'ORD-1');
    expect(spy.calls.single['zone'], '74');
    expect(spy.calls.single['building'], '43');
    expect(spy.calls.single['street'], '5');
    expect(spy.calls.single['unit'], 'A');
    expect(spy.calls.single['lat'], isNull);
    expect(spy.calls.single['lng'], isNull);
    expect(find.text('Confirm'), findsNothing);
  });

  testWidgets('AI Parse: ApiException shows a SnackBar and never calls editLocation', (tester) async {
    final spy = await _openSheet(tester, _ParseApi(fail: true), _ord(true));
    await tester.tap(find.text('AI Parse'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Parse'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
        find.descendant(of: find.byType(AiParseFlow), matching: find.text('Too many parses, wait a minute.')),
        findsOneWidget);
    expect(find.text('Confirm'), findsNothing);
    expect(find.text('Parse'), findsOneWidget); // still in the flow, can retry
    expect(spy.calls, isEmpty);
  });

  testWidgets('AI Parse: editing text after a parse drops the stale preview', (tester) async {
    final spy = await _openSheet(tester, _ParseApi(), _ord(true));
    await tester.tap(find.text('AI Parse'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Parse'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'something else');
    await tester.pumpAndSettle();
    expect(find.text('Confirm'), findsNothing);
    expect(find.text('Parse'), findsOneWidget);
    expect(spy.calls, isEmpty);
  });

  testWidgets('AI Parse button is absent for non-customer stops', (tester) async {
    await _openSheet(tester, _ParseApi(), _ord(false));
    expect(find.text('AI Parse'), findsNothing);
  });
}
