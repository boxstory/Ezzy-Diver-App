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
import 'package:ezzy_delivery/widgets/task_detail_sheet.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('card shows summary and tap opens the detail sheet', (tester) async {
    final api = MockApiService();
    final order = Order(
      id: 'ORD-9',
      recipientName: 'Alya',
      address: 'West Bay',
      city: 'Doha',
      zipCode: '38',
      deliveryWindow: const TimeWindow(),
      pickupAddress: 'Hub',
      pickupCity: 'Doha',
      pickupZipCode: '1',
      pickupWindow: const TimeWindow(),
      status: OrderStatus.inProgress,
      items: const [],
      collect: Collect(amount: '75.00', cod: '75.00', fee: '0.00'),
    );
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => OrdersProvider(api, OfflineQueue())..orders = [order]),
        // Delivery details only open while on duty.
        ChangeNotifierProvider(create: (_) => DutyProvider(LocationService(api))..onDuty = true),
      ],
      child: MaterialApp(home: Scaffold(body: TaskCard(order: order))),
    ));
    expect(find.text('Alya'), findsOneWidget);
    expect(find.textContaining('Collect'), findsOneWidget);
    // On the road: the job can be finished from the card itself.
    expect(find.text('Delivered'), findsOneWidget);
    expect(find.text('Failed'), findsOneWidget);
    expect(find.byType(TaskDetailSheet), findsNothing);

    await tester.tap(find.text('Alya'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskDetailSheet), findsOneWidget);
    expect(
        find.descendant(of: find.byType(TaskDetailSheet), matching: find.text('Delivered')), findsOneWidget);
  });
}
