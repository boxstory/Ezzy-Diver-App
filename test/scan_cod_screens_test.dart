import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/models/driver_stats.dart';
import 'package:ezzy_delivery/models/driver_work.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';
import 'package:ezzy_delivery/state/home_provider.dart';
import 'package:ezzy_delivery/state/notifications_provider.dart';
import 'package:ezzy_delivery/screens/scan_screen.dart';
import 'package:ezzy_delivery/screens/cod_screen.dart';
import 'package:ezzy_delivery/widgets/fleet/fleet_widgets.dart';
import 'package:ezzy_delivery/widgets/fmt.dart';

/// Serves [cash] as `driver/cash` and counts the dashboard loads.
class _CashApi extends MockApiService {
  _CashApi([this.cash = const {}]);
  final Map<String, dynamic> cash;
  int loads = 0;

  @override
  Future<CashSummary?> getCashSummary() async => CashSummary.fromJson(cash);

  @override
  Future<DriverStats> getEarningsSummary({String period = 'month'}) {
    loads++;
    return super.getEarningsSummary(period: period);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget wrap(Widget child, MockApiService api) => MultiProvider(
        providers: [
          Provider<ApiService>.value(value: api),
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

  testWidgets('Collected by method shows link money, only when there is some', (tester) async {
    Map<String, dynamic> line(String amount, int orders) => {'amount': amount, 'orders': orders};
    Future<List<String>> amounts(Map<String, dynamic> cash) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(wrap(const CodScreen(), _CashApi(cash)));
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      final card = find.ancestor(of: find.text('Collected by method'), matching: find.byType(FleetCard));
      return [
        for (final t in tester.widgetList<Text>(find.descendant(of: card, matching: find.byType(Text))))
          if (t.data!.endsWith(' QAR')) t.data!.replaceAll(RegExp('[^0-9.]'), ''),
      ];
    }

    final cash = {
      'cash': line('100.00', 2), 'fawran': line('50.00', 1), 'card': line('20.00', 1),
      'prepaid': line('0.00', 3),
    };
    final shown = await amounts({...cash, 'link': line('30.50', 1), 'total': '200.50'});
    expect(find.text('Payment link'), findsOneWidget);
    expect(shown.last, '200.50');
    expect(sumMoney(shown.take(shown.length - 1)), shown.last); // the rows add up

    for (final link in [{'link': line('0.00', 0)}, <String, dynamic>{}]) {
      await amounts({...cash, ...link, 'total': '170.00'});
      expect(find.text('Collected by method'), findsOneWidget);
      expect(find.text('Payment link'), findsNothing);
    }
  });

  testWidgets('the COD tab reloads after Settle COD', (tester) async {
    final api = _CashApi();
    await tester.pumpWidget(wrap(const CodScreen(), api));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    final before = api.loads;
    await tester.tap(find.text('Settle COD'));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(api.loads, before);
    await tester.pageBack();
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(find.text('COD In-Hand'), findsOneWidget);
    expect(api.loads, before + 1);
  });

  testWidgets('CodScreen renders in-hand, to-collect and collected sections', (tester) async {
    await tester.pumpWidget(wrap(const CodScreen(), MockApiService()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(find.text('COD In-Hand'), findsOneWidget);
    expect(find.text('To collect'), findsOneWidget);
    expect(find.textContaining('Collected — '), findsOneWidget);
    expect(find.textContaining('QAR'), findsWidgets);
  });
}
