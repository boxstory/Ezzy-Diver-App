import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/state/earnings_provider.dart';
import 'package:ezzy_delivery/screens/earnings_screen.dart';
import 'package:ezzy_delivery/screens/transaction_detail_screen.dart';
import 'package:ezzy_delivery/screens/settlement_detail_screen.dart';

void main() {
  Widget wrap(Widget child, ApiService api) => MultiProvider(
        providers: [
          Provider<ApiService>.value(value: api),
          ChangeNotifierProvider(create: (_) => EarningsProvider(api)),
        ],
        child: MaterialApp(home: child),
      );

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  }

  testWidgets('TransactionDetailScreen shows fields and notes', (tester) async {
    await tester.pumpWidget(wrap(const TransactionDetailScreen(code: 'TXN-1001'), MockApiService()));
    await settle(tester);
    expect(find.text('Delivery Earning'), findsWidgets);
    expect(find.textContaining('Auto-credited'), findsOneWidget);
  });

  testWidgets('SettlementDetailScreen shows breakdown and nested transactions', (tester) async {
    await tester.pumpWidget(wrap(const SettlementDetailScreen(code: 'STL-1'), MockApiService()));
    await settle(tester);
    expect(find.text('Paid'), findsWidgets);
    // Nested transactions from the detail payload (scroll the card into view).
    await tester.scrollUntilVisible(find.textContaining('TXN-1001'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('TXN-1001'), findsOneWidget);
  });

  testWidgets('earnings rows show a chevron affordance for their tap', (tester) async {
    await tester.pumpWidget(wrap(const EarningsScreen(), MockApiService()));
    await settle(tester);
    // The tappable transaction/settlement rows should hint they are tappable.
    expect(find.byIcon(Icons.chevron_right), findsWidgets);
  });

  testWidgets('tapping an earnings transaction opens its detail', (tester) async {
    await tester.pumpWidget(wrap(const EarningsScreen(), MockApiService()));
    await settle(tester);
    // First transaction row title is its type display.
    await tester.tap(find.text('Delivery Earning').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.byType(TransactionDetailScreen), findsOneWidget);
  });
}
