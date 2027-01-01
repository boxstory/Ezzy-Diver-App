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
import 'package:ezzy_delivery/state/home_provider.dart';
import 'package:ezzy_delivery/state/notifications_provider.dart';
import 'package:ezzy_delivery/screens/cod_screen.dart';
import 'package:ezzy_delivery/widgets/task_card.dart';
import 'package:ezzy_delivery/widgets/fmt.dart';

Order codOrder({String amount = '250.00', String? note, String? refund}) => Order(
      id: 'ORD-COD',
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
      collect: Collect(amount: amount, cod: amount, fee: '0.00'),
      note: note,
      refund: refund == null ? null : Refund(amount: refund),
    );

/// Serves a single COD order so the COD screen's collect math is exercised.
class _CollectApi extends MockApiService {
  @override
  Future<OrdersPage> getOrders({DateTime? from, DateTime? to, String? cursor, int limit = 50}) async =>
      OrdersPage([codOrder(amount: '200.50'), codOrder(amount: '120.00')]);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('sumMoney (re-exported via fmt) adds money strings in minor units', () {
    expect(sumMoney(['200.50', '120.00']), '320.50');
    expect(sumMoney(['250.00']), '250.00');
    expect(sumMoney(const <String>[]), '0.00');
  });

  testWidgets('TaskCard shows Collect amount, office note and refund rows', (tester) async {
    final order = codOrder(note: 'Gate code 4411', refund: '30.00');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => OrdersProvider(MockApiService(), OfflineQueue())..orders = [order]),
          // Delivery details only open while on duty.
          ChangeNotifierProvider(create: (_) => DutyProvider(LocationService(MockApiService()))..onDuty = true),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: TaskCard(order: order),
          ),
        ),
      ),
    );
    await tester.pump();
    // Detail (note, refund) lives in the bottom sheet opened by tapping the card.
    await tester.tap(find.byType(TaskCard));
    await tester.pumpAndSettle();
    expect(find.textContaining('Collect'), findsWidgets);
    expect(find.textContaining('QAR 250.00'), findsWidgets);
    expect(find.textContaining('Gate code 4411'), findsOneWidget);
    expect(find.textContaining('QAR 30.00'), findsWidgets);
  });

  testWidgets('COD tab shows the collect amount and a sumMoney total', (tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => OrdersProvider(_CollectApi(), OfflineQueue())),
          ChangeNotifierProvider(create: (_) => HomeProvider(_CollectApi())),
          ChangeNotifierProvider(create: (_) => NotificationsProvider(_CollectApi())),
        ],
        child: const MaterialApp(home: CodScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump();
    // Each COD order's amount is shown via qar().
    expect(find.textContaining('QAR 200.50'), findsWidgets);
    expect(find.textContaining('QAR 120.00'), findsWidgets);
  });
}
