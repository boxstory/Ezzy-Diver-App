import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ezzy_delivery/models/contact.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/location_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/state/duty_provider.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';
import 'package:ezzy_delivery/widgets/task_card.dart';
import 'package:ezzy_delivery/widgets/task_detail_sheet.dart';

Order _order(ContactSummary? contact) => Order(
      id: 'ORD-1',
      recipientName: 'Alya',
      recipientPhone: '+97455512345',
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
      pickupStore: const Store(name: 'Ezzy Store'),
      contact: contact,
    );

Widget _wrap(Order order, Widget child) => MultiProvider(
      providers: [
        ChangeNotifierProvider(
            create: (_) => OrdersProvider(MockApiService(), OfflineQueue())..orders = [order]),
        ChangeNotifierProvider(create: (_) => DutyProvider(LocationService(MockApiService()))),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    );

final _three = ContactSummary(
  attempts: 3,
  lastCallAt: DateTime.utc(2026, 12, 20, 12, 30),
  longestDurationSec: 75,
  outcome: 'non_reachable',
  trackingUnavailable: false,
);

void main() {
  testWidgets('detail sheet shows attempts, longest duration', (tester) async {
    final o = _order(_three);
    await tester.pumpWidget(_wrap(o, TaskDetailSheet(order: o, scrollController: ScrollController())));
    await tester.pumpAndSettle();
    expect(find.text('3 call attempts'), findsOneWidget);
    expect(find.textContaining('longest 1:15'), findsOneWidget);
    expect(find.textContaining('call tracking was off'), findsNothing);
  });

  testWidgets('detail sheet shows nothing when contact is null', (tester) async {
    final o = _order(null);
    await tester.pumpWidget(_wrap(o, TaskDetailSheet(order: o, scrollController: ScrollController())));
    await tester.pumpAndSettle();
    expect(find.textContaining('call attempt'), findsNothing);
    expect(find.text('CONTACT'), findsNothing);
  });

  testWidgets('task card shows summary and tracking-off note', (tester) async {
    final o = _order(_three);
    await tester.pumpWidget(_wrap(o, SingleChildScrollView(child: TaskCard(order: o))));
    expect(find.text('3 call attempts'), findsOneWidget);

    final off = _order(const ContactSummary(
        attempts: 0, longestDurationSec: 0, outcome: 'none', trackingUnavailable: true));
    await tester.pumpWidget(_wrap(off, SingleChildScrollView(child: TaskCard(order: off))));
    expect(find.textContaining('call tracking was off'), findsOneWidget);
  });

  testWidgets('task card shows nothing when contact is null', (tester) async {
    final o = _order(null);
    await tester.pumpWidget(_wrap(o, SingleChildScrollView(child: TaskCard(order: o))));
    expect(find.textContaining('call attempt'), findsNothing);
  });
}
