import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/models/driver_work.dart';
import 'package:ezzy_delivery/models/settlement.dart';
import 'package:ezzy_delivery/screens/cod_screen.dart';
import 'package:ezzy_delivery/screens/home_screen.dart';
import 'package:ezzy_delivery/screens/settlement_detail_screen.dart';
import 'package:ezzy_delivery/screens/transaction_detail_screen.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/state/home_provider.dart';
import 'package:ezzy_delivery/state/notifications_provider.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';
import 'package:ezzy_delivery/theme.dart';
import 'package:ezzy_delivery/widgets/fleet/fleet_widgets.dart';

/// The mock dashboard counts 2 unsettled COD orders; [handin] says which still have cash.
class _HandinApi extends MockApiService {
  _HandinApi(this.handin);
  final Map<String, String>? handin;
  @override
  Future<CashSummary?> getCashSummary() async => CashSummary.fromJson({'handin': handin});
}

class _LongNoteApi extends MockApiService {
  static const note = 'Paid by bank transfer after the office checked every order of the week with the driver.';
  @override
  Future<Settlement> getSettlement(String code) async => Settlement.fromJson({
        'settlement_code': code, 'net_amount': '100.00', 'gross_earnings': '100.00', 'notes': note,
      });
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(WidgetTester tester, Widget screen, {MockApiService? api, bool dark = false}) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final a = api ?? MockApiService();
    await tester.pumpWidget(MultiProvider(
      key: UniqueKey(),
      providers: [
        Provider<ApiService>.value(value: a),
        ChangeNotifierProvider(create: (_) => OrdersProvider(a, OfflineQueue())),
        ChangeNotifierProvider(create: (_) => HomeProvider(a)),
        ChangeNotifierProvider(create: (_) => NotificationsProvider(a)),
      ],
      child: MaterialApp(theme: dark ? ezzyDarkTheme : ezzyTheme, home: screen),
    ));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  /// Every text in the card called [title] can be read on the card's colour.
  void expectReadable(WidgetTester tester, String title, Color surface) {
    final card = find.ancestor(of: find.text(title), matching: find.byType(FleetCard));
    expect(card, findsOneWidget);
    final texts = find.descendant(of: card, matching: find.byType(RichText));
    var checked = 0;
    for (final t in tester.widgetList<RichText>(texts)) {
      final style = t.text.style;
      if (style?.color == null || style?.fontFamily == 'MaterialIcons') continue;
      checked++;
      expect(_contrast(style!.color!, surface), greaterThanOrEqualTo(4.5),
          reason: '"${t.text.toPlainText()}" in "$title"');
    }
    expect(checked, greaterThan(1));
  }

  for (final dark in [true, false]) {
    final mode = dark ? 'dark' : 'light';
    final surface = dark ? EzzyColors.darkSurface : EzzyColors.surface;

    testWidgets('transaction details can be read in $mode mode', (tester) async {
      await open(tester, const TransactionDetailScreen(code: 'TXN-1001'), dark: dark);
      expectReadable(tester, 'Details', surface);
      expectReadable(tester, 'Running balances', surface);
    });

    testWidgets('settlement details can be read in $mode mode', (tester) async {
      await open(tester, const SettlementDetailScreen(code: 'STL-1'), dark: dark);
      final cards = find.byType(FleetCard);
      expect(cards, findsWidgets);
      for (final c in tester.widgetList<FleetCard>(cards)) {
        if (c.title != null && c.title != 'Transactions') expectReadable(tester, c.title!, surface);
      }
    });
  }

  testWidgets('a long settlement value wraps inside the card', (tester) async {
    await open(tester, const SettlementDetailScreen(code: 'STL-1'), api: _LongNoteApi());
    expect(tester.takeException(), isNull);
    final note = find.text(_LongNoteApi.note);
    final card = find.ancestor(of: note, matching: find.byType(FleetCard));
    expect(tester.getRect(note).right, lessThanOrEqualTo(tester.getRect(card).right));
    expect(tester.getSize(find.text('Notes')).width, greaterThan(40)); // the label is not squeezed out
    // A short value still ends at the right edge, in line with the long one.
    final breakdown = find.ancestor(of: find.text('Breakdown'), matching: find.byType(FleetCard));
    final amount = find.descendant(of: breakdown, matching: find.text('100.00 QAR')).first;
    expect(tester.widget<Text>(amount).textAlign, TextAlign.end);
    expect(tester.getRect(amount).right, tester.getRect(note).right);
  });

  testWidgets('the settlement help on the COD tab can be read in dark mode', (tester) async {
    await open(tester, const CodScreen(), dark: true);
    final help = tester.widget<Text>(find.textContaining('Hand the cash you are holding'));
    expect(_contrast(help.style!.color!, EzzyColors.darkSurface), greaterThanOrEqualTo(4.5));
  });

  for (final (name, screen) in [('Home', const HomeScreen()), ('COD tab', const CodScreen())]) {
    testWidgets('$name: the badge counts only orders with cash to hand in', (tester) async {
      await open(tester, screen, api: _HandinApi({'7': '220.00'}));
      expect(find.text('1 to settle'), findsOneWidget);
      expect(find.text('2 to settle'), findsNothing);
    });

    testWidgets('$name: no badge when no cash is held', (tester) async {
      await open(tester, screen, api: _HandinApi({}));
      expect(find.text('COD In-Hand'), findsOneWidget);
      expect(find.textContaining('to settle'), findsNothing);
    });

    testWidgets('$name: an older server keeps its own count', (tester) async {
      await open(tester, screen, api: _HandinApi(null));
      expect(find.text('2 to settle'), findsOneWidget);
    });
  }
}
