import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/screens/hub_batches_screen.dart';
import 'package:ezzy_delivery/screens/hub_batch_detail_screen.dart';

void main() {
  Widget wrap(ApiService api) => Provider<ApiService>.value(
        value: api,
        child: const MaterialApp(home: HubBatchesScreen()),
      );

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  }

  testWidgets('lists hub batches', (tester) async {
    await tester.pumpWidget(wrap(MockApiService()));
    await settle(tester);
    expect(find.text('Hub Pickups'), findsOneWidget);
    expect(find.text('HB-2026-001'), findsOneWidget);
    expect(find.text('HB-2026-002'), findsOneWidget);
  });

  testWidgets('tapping a batch opens its detail with orders and Accept', (tester) async {
    // The page scrolls; show all of it so the button is built.
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(MockApiService()));
    await settle(tester);

    await tester.tap(find.text('HB-2026-001'));
    await settle(tester);

    expect(find.byType(HubBatchDetailScreen), findsOneWidget);
    expect(find.text('Ahmed Ali'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Accept batch'), findsOneWidget);
  });

  testWidgets('accepting an assigned batch advances its status', (tester) async {
    // The page scrolls; show all of it so the button is built.
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(MockApiService()));
    await settle(tester);
    await tester.tap(find.text('HB-2026-001'));
    await settle(tester);

    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Accept batch'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Accept batch'));
    await tester.pump(); // isBusy
    await tester.pump(const Duration(seconds: 1)); // accept + list reload
    await tester.pump(); // continuation sets the detail reload future
    await tester.pump(const Duration(milliseconds: 500)); // detail reload resolves
    await tester.pump();

    expect(find.widgetWithText(FilledButton, 'Accept batch'), findsNothing);
    expect(find.textContaining('Accepted'), findsWidgets);
  });
}
