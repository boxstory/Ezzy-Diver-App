import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/screens/cod_reconcile_screen.dart';

void main() {
  Widget wrap(ApiService api) => Provider<ApiService>.value(
        value: api,
        child: const MaterialApp(home: CodReconcileScreen()),
      );

  testWidgets('lists pending COD tasks and a submit action', (tester) async {
    await tester.pumpWidget(wrap(MockApiService()));
    await tester.pump(); // spinner
    await tester.pump(const Duration(milliseconds: 400)); // load resolves
    await tester.pump();

    expect(find.text('Settle COD'), findsOneWidget);
    expect(find.text('Michael Davis'), findsOneWidget);
    expect(find.text('Sara Hassan'), findsOneWidget);
    expect(find.text('Submit'), findsOneWidget);
  });

  testWidgets('select all then submit settles everything and shows a snackbar', (tester) async {
    await tester.pumpWidget(wrap(MockApiService()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    await tester.tap(find.text('Select all'));
    await tester.pump();
    await tester.ensureVisible(find.text('Submit'));
    await tester.pump();
    await tester.tap(find.text('Submit'));
    await tester.pump(); // submitting
    await tester.pump(const Duration(milliseconds: 600)); // submit future resolves
    await tester.pump(); // continuation: showSnackBar scheduled
    await tester.pump(const Duration(milliseconds: 300)); // snackbar animates in

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('All COD settled'), findsOneWidget);
  });

  testWidgets('switching single→bulk resets the payment method to a valid one', (tester) async {
    await tester.pumpWidget(wrap(MockApiService()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    // Select one task, then pick POS (valid only for a single submit).
    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.pump();
    final pos = find.widgetWithText(ChoiceChip, 'POS');
    await tester.ensureVisible(pos);
    await tester.pump();
    await tester.tap(pos);
    await tester.pump();

    // Add a second task → bulk; POS is no longer offered.
    await tester.tap(find.text('Select all'));
    await tester.pump();
    expect(find.widgetWithText(ChoiceChip, 'POS'), findsNothing);

    // The selected method must remain truthful: CASH is now selected.
    final cash = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'CASH'));
    expect(cash.selected, isTrue);
  });
}
