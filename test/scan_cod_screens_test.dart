import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';
import 'package:ezzy_delivery/state/home_provider.dart';
import 'package:ezzy_delivery/state/notifications_provider.dart';
import 'package:ezzy_delivery/screens/scan_screen.dart';
import 'package:ezzy_delivery/screens/cod_screen.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget wrap(Widget child, MockApiService api) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => OrdersProvider(api, OfflineQueue())),
          ChangeNotifierProvider(create: (_) => HomeProvider(api)),
          ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
        ],
        child: MaterialApp(home: child),
      );

  testWidgets('ScanScreen renders lookup + assigned pickups', (tester) async {
    await tester.pumpWidget(wrap(const ScanScreen(), MockApiService()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(find.text('Scan a pickup'), findsOneWidget);
    // SectionHeader renders its label upper-cased.
    expect(find.text('ASSIGNED PICKUPS'), findsOneWidget);

    // Typing a code that matches nothing shows the empty-result message.
    await tester.enterText(find.byType(TextField), 'zzz-no-match');
    await tester.pump();
    expect(find.text('No matching order in your list.'), findsOneWidget);
  });

  testWidgets('CodScreen renders in-hand, to-collect and collected sections', (tester) async {
    await tester.pumpWidget(wrap(const CodScreen(), MockApiService()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(find.text('COD In-Hand'), findsOneWidget);
    expect(find.text('To collect'), findsOneWidget);
    expect(find.text('Collected — pending settlement'), findsOneWidget);
    expect(find.textContaining('QAR'), findsWidgets);
  });
}
