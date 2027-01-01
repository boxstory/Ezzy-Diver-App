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
import 'package:ezzy_delivery/widgets/task_card.dart';

final _updated = DateTime.utc(2026, 1, 2, 3, 4, 5);

Order _deliveredOrder() => Order(
      id: 'SEM336-1003-AE155',
      recipientName: 'Alya',
      address: 'West Bay, Doha',
      city: 'Doha',
      zipCode: '38',
      deliveryWindow: const TimeWindow(),
      pickupAddress: 'Hub',
      pickupCity: 'Doha',
      pickupZipCode: '1',
      pickupWindow: const TimeWindow(),
      status: OrderStatus.delivered,
      items: const [],
      proofOfDelivery: 'https://ezzydelivery.qa/signed/proof.jpg?exp=123',
      updatedAt: _updated,
    );

/// Records fetch() calls so the one-shot refresh on an expired link is visible.
class _SpyOrders extends OrdersProvider {
  _SpyOrders() : super(MockApiService(), OfflineQueue());
  int fetches = 0;
  @override
  Future<void> fetch({bool silent = false}) async {
    fetches++;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('proof photo is keyed by order id + updatedAt, not the signed URL', (tester) async {
    final spy = _SpyOrders()..orders = [_deliveredOrder()];
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<OrdersProvider>.value(value: spy),
          // Delivery details only open while on duty.
          ChangeNotifierProvider(create: (_) => DutyProvider(LocationService(MockApiService()))..onDuty = true),
        ],
        child: MaterialApp(home: Scaffold(body: TaskCard(order: _deliveredOrder()))),
      ),
    );
    await tester.pump();
    // The proof image now lives in the detail sheet opened by tapping the card.
    await tester.tap(find.byType(TaskCard));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final img = tester.widget<Image>(find.byType(Image));
    expect(img.key, const ValueKey('SEM336-1003-AE155:2026-01-02 03:04:05.000Z'));
  });

  testWidgets('an expired/broken proof link triggers exactly one silent refresh', (tester) async {
    final spy = _SpyOrders()..orders = [_deliveredOrder()];
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<OrdersProvider>.value(value: spy),
          // Delivery details only open while on duty.
          ChangeNotifierProvider(create: (_) => DutyProvider(LocationService(MockApiService()))..onDuty = true),
        ],
        child: MaterialApp(home: Scaffold(body: TaskCard(order: _deliveredOrder()))),
      ),
    );
    // Image.network fails under flutter_test (HTTP returns 400): the
    // errorBuilder fires. Pump several frames to prove the refresh is one-shot.
    await tester.pump();
    await tester.tap(find.byType(TaskCard));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(spy.fetches, 1);
  });
}
