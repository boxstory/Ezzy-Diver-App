import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ezzy_delivery/models/transaction.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/state/earnings_provider.dart';
import 'package:ezzy_delivery/state/notifications_provider.dart';
import 'package:ezzy_delivery/screens/earnings_screen.dart';
import 'package:ezzy_delivery/screens/notifications_screen.dart';
import 'package:ezzy_delivery/theme.dart';

/// Returns one credit and one debit transaction so the debit's sign colouring
/// can be asserted.
class _DebitApi extends MockApiService {
  @override
  Future<List<Transaction>> getTransactions({String? type, DateTime? from, DateTime? to}) async {
    final now = DateTime.now().toIso8601String();
    return [
      Transaction.fromJson({
        'transaction_code': 'T1', 'transaction_type': 'earning',
        'transaction_type_display': 'Delivery Earning', 'amount': '25', 'created_at': now,
      }),
      Transaction.fromJson({
        'transaction_code': 'T2', 'transaction_type': 'penalty',
        'transaction_type_display': 'Penalty', 'amount': '-15', 'created_at': now,
      }),
    ];
  }
}

void main() {
  test('cash handed in goes out, collections come in, neither is an earning', () {
    Transaction tx(String type, String amount) =>
        Transaction(code: 'T', type: type, typeDisplay: type, amount: amount);
    expect(tx('cod_deposit', '16744.00').signedAmount, '-16744.00');
    expect(tx('door_refund', '-50.00').signedAmount, '+50.00');
    expect(tx('cod_collection', '897.00').signedAmount, '+897.00');
    expect(tx('earning', '15.00').signedAmount, '+15.00');
    expect(tx('deduction', '-15.00').signedAmount, '-15.00');
    expect(tx('cod_collection', '0.00').signedAmount, '0.00');
    expect(tx('cod_deposit', '5').isCustomerCash, isTrue);
    expect(tx('earning', '5').isCustomerCash, isFalse);
  });

  testWidgets('EarningsScreen renders wallet, period tabs and lists', (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => EarningsProvider(MockApiService()),
      child: const MaterialApp(home: EarningsScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(find.text('Total Earnings'), findsOneWidget);
    expect(find.text('Week'), findsOneWidget);
    expect(find.text('Month'), findsOneWidget);
    // Scroll the lazy ListView to reach the lower sections.
    await tester.scrollUntilVisible(find.text('Settlements'), 300);
    expect(find.text('Settlements'), findsOneWidget);
  });

  testWidgets('EarningsScreen colours a debit transaction red', (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => EarningsProvider(_DebitApi()),
      child: const MaterialApp(home: EarningsScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    await tester.scrollUntilVisible(find.text('-15.00 QAR'), 300);
    final debit = tester.widget<Text>(find.text('-15.00 QAR'));
    expect(debit.style?.color, EzzyColors.danger);
    // A credit stays green.
    final credit = tester.widget<Text>(find.text('+25.00 QAR'));
    expect(credit.style?.color, EzzyColors.success);
  });

  testWidgets('NotificationsScreen Unread filter drops items once read', (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => NotificationsProvider(MockApiService()),
      child: const MaterialApp(home: NotificationsScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    // Switch to the Unread view (reloads with unreadOnly=true).
    await tester.tap(find.text('Unread'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('New task assigned'), findsOneWidget);

    // Marking all read must remove them from the Unread view, not leave them.
    await tester.tap(find.text('Mark all read'));
    await tester.pump();
    expect(find.text('New task assigned'), findsNothing);
    expect(find.text('No Notifications'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('NotificationsScreen lists items and marks one read on tap', (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => NotificationsProvider(MockApiService()),
      child: const MaterialApp(home: NotificationsScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(find.textContaining('unread'), findsOneWidget);
    expect(find.text('New task assigned'), findsOneWidget);

    // Mark all read clears the unread banner to "All caught up".
    await tester.tap(find.text('Mark all read'));
    await tester.pump();
    expect(find.text('All caught up'), findsOneWidget);
    // Drain the mock's pending timer so the test ends clean.
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('EarningsScreen breakdown tiles label currency as QAR, not QR', (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => EarningsProvider(MockApiService()),
      child: const MaterialApp(home: EarningsScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(find.text('This Period (QAR)'), findsOneWidget);
    expect(find.text('To Settle (QAR)'), findsOneWidget);
    // The old (QR) labels must be gone — one label everywhere.
    expect(find.text('This Period (QR)'), findsNothing);
    expect(find.text('To Settle (QR)'), findsNothing);
  });
}
