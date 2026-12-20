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
}
