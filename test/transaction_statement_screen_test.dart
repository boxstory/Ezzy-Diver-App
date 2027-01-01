import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ezzy_delivery/models/driver_profile.dart';
import 'package:ezzy_delivery/screens/transaction_detail_screen.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/cod_slip_share.dart';
import 'package:ezzy_delivery/theme.dart';

import 'cod_statement_fake.dart';
import 'slip_share_fake.dart';

class _ArabicName extends StatementApi {
  _ArabicName(super.json);
  @override
  Future<DriverProfile> getProfile() async =>
      const DriverProfile(id: '1', code: 'DRV-77', name: 'أحمد علي');
}

void main() {
  Future<void> open(WidgetTester tester, Map<String, dynamic> json,
      {ApiService? api, Size size = const Size(400, 2400), double textScale = 1, ThemeData? theme}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(Provider<ApiService>.value(
      value: api ?? StatementApi(json),
      child: MaterialApp(
        theme: theme ?? ezzyTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const TransactionDetailScreen(code: 'CODD-1'),
      ),
    ));
    await tester.pumpAndSettle();
  }

  /// The amount on the line called [label].
  Finder line(String label, String amount) => find.descendant(
      of: find.ancestor(of: find.text(label), matching: find.byType(Row)).first,
      matching: find.text(amount));

  testWidgets('a mixed hand-in shows cash, electronic payments and the total', (tester) async {
    await open(tester, handInJson(mixedStatement()));
    expect(find.text('Statement'), findsOneWidget);
    expect(line('ORD-1', '250.00 QAR'), findsOneWidget);
    expect(line('T2', '200.00 QAR'), findsOneWidget);
    expect(line('Adjustment', '-20.00 QAR'), findsOneWidget);
    expect(line('Cash handed in', '430.00 QAR'), findsOneWidget);
    expect(line('Fawran', '1,120.50 QAR'), findsOneWidget);
    expect(find.text('Ref 97455512345'), findsOneWidget);
    expect(line('Payment link', '40.00 QAR'), findsOneWidget);
    expect(line('Total Fawran', '1,120.50 QAR'), findsOneWidget);
    expect(line('Total Card / POS', '20.00 QAR'), findsOneWidget);
    expect(line('Total Payment link', '40.00 QAR'), findsOneWidget);
    expect(find.text('Total Bank transfer'), findsNothing);
    expect(line('Total', '1,610.50 QAR'), findsOneWidget);
    double top(String title) => tester.getTopLeft(find.text(title)).dy;
    expect(top('Details'), lessThan(top('Statement')));
    expect(top('Statement'), lessThan(top('Running balances')));
  });

  testWidgets('no adjustment line at zero', (tester) async {
    await open(tester, handInJson({...mixedStatement(), 'cash': '450.00', 'cash_adjustment': '0.00'}));
    expect(find.text('Cash handed in'), findsOneWidget);
    expect(find.text('Adjustment'), findsNothing);
  });

  testWidgets('a hand-in below zero says who pays', (tester) async {
    await open(tester, handInJson(negativeStatement()));
    expect(line('Cash handed in', '-1,150.00 QAR'), findsOneWidget);
    expect(find.text('Below zero: the office pays the driver QAR 1,150.00.'), findsOneWidget);
  });

  testWidgets('a 0.00 confirmation reads as electronic payments confirmed', (tester) async {
    await open(tester, handInJson(confirmedStatement()));
    expect(find.text('Electronic payments confirmed'), findsOneWidget);
    expect(find.text('COD Deposit to Admin'), findsNothing);
    expect(find.text('Cash handed in'), findsNothing);
    expect(find.text('1,180.50 QAR'), findsNWidgets(2)); // on top and as the total
    expect(find.text('+0.00 QAR'), findsNothing);
    expect(line('Total', '1,180.50 QAR'), findsOneWidget);
  });

  testWidgets('another type has no card and no button', (tester) async {
    await open(tester, handInJson(null, type: 'earning'));
    expect(find.text('Details'), findsOneWidget);
    expect(find.text('Statement'), findsNothing);
    expect(find.text('Share slip'), findsNothing);
  });

  for (final (name, theme) in [('light', ezzyTheme), ('dark', ezzyDarkTheme)]) {
    testWidgets('a long list scrolls on a small phone with large text, $name', (tester) async {
      final s = mixedStatement();
      await open(
          tester,
          handInJson({
            ...s,
            'cash_items': [
              for (var i = 0; i < 100; i++)
                {'order_number': 'ORDER-WITH-A-LONG-NUMBER-$i', 'amount': '12345.00'},
            ],
          }),
          size: const Size(320, 600),
          textScale: 1.3,
          theme: theme);
      await tester.scrollUntilVisible(find.text('Running balances'), 400, maxScrolls: 200);
      expect(find.text('Running balances'), findsOneWidget);
    });
  }

  testWidgets('shares the slip under its code', (tester) async {
    final shared = fakeShareSheet();
    await open(tester, handInJson(mixedStatement()));
    await tester.tap(shareButton);
    await tester.pump();
    expect(shareEnabled(tester), isFalse); // one slip at a time
    await tester.pumpAndSettle();
    expect(shareEnabled(tester), isTrue);
    expect(shared.keys, ['cod-slip-CODD-1.pdf']);
    final text = pdfText(shared.values.single);
    expect(text, contains('Alex Ray'));
    expect(text, contains('Total 1,610.50 QAR'));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('the slip shared before is deleted, the new one is not', (tester) async {
    final folder = Directory.systemTemp.createTempSync('share');
    addTearDown(() => folder.deleteSync(recursive: true));
    final old = File('${folder.path}/cod-slip-OLD.pdf')..writeAsStringSync('x');
    final fresh = File('${folder.path}/cod-slip-CODD-1.pdf');
    fakeShareSheet(folder: folder);
    sharePdf = (bytes, name) async => fresh.writeAsBytesSync(bytes);
    await open(tester, handInJson(mixedStatement()));
    await shareSlip(tester);
    expect(old.existsSync(), isFalse);
    expect(fresh.existsSync(), isTrue);
  });

  testWidgets('a driver name the font cannot print becomes the driver code', (tester) async {
    final shared = fakeShareSheet();
    final json = handInJson(mixedStatement());
    await open(tester, json, api: _ArabicName(json));
    await shareSlip(tester);
    expect(pdfText(shared.values.single), contains('DRV-77'));
  });

  testWidgets('a failed share says the hand-in is not affected', (tester) async {
    fakeShareSheet(error: Exception('no share sheet'));
    await open(tester, handInJson(mixedStatement()));
    await shareSlip(tester);
    expect(find.text('Could not share the slip. Your hand-in is not affected.'), findsOneWidget);
    expect(find.text('Statement'), findsOneWidget);
  });
}
