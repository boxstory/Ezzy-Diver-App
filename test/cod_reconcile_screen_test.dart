import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ezzy_delivery/models/cod_submit_result.dart';
import 'package:ezzy_delivery/models/transaction.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/screens/cod_reconcile_screen.dart';
import 'package:ezzy_delivery/theme.dart';

import 'cod_office_fake.dart';
import 'cod_statement_fake.dart';
import 'slip_share_fake.dart';

/// Answers a hand-in only when told to.
class _SlowSubmit extends FakeOffice {
  _SlowSubmit(super.pending);
  final gate = Completer<void>();
  @override
  Future<CodSubmitResult> submitCod(int taskId,
      {String paymentMethod = 'cash', Map<String, String>? paymentSplit, String? notes}) async {
    await gate.future;
    return super.submitCod(taskId, paymentMethod: paymentMethod, paymentSplit: paymentSplit);
  }
}

/// Answers the transaction of a hand-in with [slip], or fails without one.
class _SlipOffice extends FakeOffice {
  _SlipOffice(super.pending, {super.after, super.result});
  Map<String, dynamic>? slip;

  /// While set, the answer waits for it.
  Completer<void>? gate;
  @override
  Future<Transaction> getTransaction(String code) async {
    await gate?.future;
    return slip == null
        ? throw const ApiException(ApiErrorKind.network, '')
        : Transaction.fromJson(slip!);
  }
}

void main() {
  Widget wrap(ApiService api) => Provider<ApiService>.value(
        value: api,
        child: const MaterialApp(home: CodReconcileScreen()),
      );

  /// Opens the screen on a page tall enough to build every card.
  Future<void> open(WidgetTester tester, ApiService api,
      {double width = 400, double textScale = 1, ThemeData? theme}) async {
    tester.view.physicalSize = Size(width, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(Provider<ApiService>.value(
      value: api,
      child: MaterialApp(
        theme: theme ?? ezzyTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const CodReconcileScreen(),
      ),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> tick(WidgetTester tester, String customer) =>
      tap(tester, find.widgetWithText(CheckboxListTile, customer));

  Finder inRow(String customer, String text) => find.descendant(
      of: find.widgetWithText(CheckboxListTile, customer), matching: find.text(text));

  Finder inDialog(Pattern text) =>
      find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(text));

  final splitButton = find.text('Customer paid part electronically');
  Finder field(String label) => find.widgetWithText(TextField, label);
  FilledButton save(WidgetTester tester) =>
      tester.widget(find.widgetWithText(FilledButton, 'Save'));

  Future<void> enterSplit(WidgetTester tester, String cash, String fawran) async {
    await tester.enterText(field('Cash'), cash);
    await tester.enterText(field('Fawran'), fawran);
    await tester.pumpAndSettle();
  }

  testWidgets('lists pending COD tasks and a submit action', (tester) async {
    await tester.pumpWidget(wrap(MockApiService()));
    await tester.pump(); // spinner
    await tester.pump(const Duration(milliseconds: 400)); // load resolves
    await tester.pump();

    expect(find.text('Settle COD'), findsOneWidget);
    expect(find.text('Michael Davis'), findsWidgets);
    expect(find.text('Sara Hassan'), findsOneWidget);
    expect(find.text('Select orders to submit'), findsOneWidget);
  });

  testWidgets('select all then submit settles everything and shows a snackbar', (tester) async {
    await tester.pumpWidget(wrap(MockApiService()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    await tester.tap(find.text('Select all'));
    await tester.pump();
    final submit = find.textContaining('Submit QAR');
    await tester.ensureVisible(submit);
    await tester.pump();
    await tester.tap(submit);
    await tester.pumpAndSettle(); // nothing is sent before the driver confirms
    expect(find.text('All COD settled'), findsNothing);
    await tester.tap(find.text('Yes, submit'));
    await tester.pump(); // submitting
    await tester.pump(const Duration(milliseconds: 600)); // submit future resolves
    await tester.pump(); // continuation: showSnackBar scheduled
    await tester.pump(const Duration(milliseconds: 300)); // snackbar animates in

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('All COD settled'), findsOneWidget);
  });

  testWidgets('one order and many are offered the same methods', (tester) async {
    final office = FakeOffice({'tasks': [codTask(1), codTask(2)]});
    await open(tester, office);
    List<String> offered() => [
          for (final c in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)))
            (c.label as Text).data!,
        ];
    await tick(tester, 'Customer 1');
    expect(offered(), ['Cash', 'Fawran', 'Bank transfer']);
    await tap(tester, find.widgetWithText(ChoiceChip, 'Bank transfer'));
    await tap(tester, find.text('Select all'));
    expect(offered(), ['Cash', 'Fawran', 'Bank transfer']);
    await tap(tester, find.text('Submit QAR 1,000.00'));
    expect(inDialog('2 orders · Bank transfer'), findsOneWidget);
    await tap(tester, find.text('Yes, submit'));
    expect(office.sent.single, {'many': [1, 2], 'method': 'bank'});
  });

  testWidgets('the demo figures agree on this screen', (tester) async {
    await open(tester, MockApiService());
    expect(find.text('300.50 QAR'), findsOneWidget); // Pending COD
    expect(inRow('Michael Davis', '100.00 QAR'), findsOneWidget);
    expect(inRow('Michael Davis', 'Card / POS QAR 20.00 already paid'), findsOneWidget);
    expect(inRow('Sara Hassan', '200.50 QAR'), findsOneWidget);
    await tap(tester, find.text('Select all'));
    expect(find.text('2 of 2 selected · QAR 300.50'), findsOneWidget);
    expect(find.text('Submit QAR 300.50'), findsOneWidget);
  });

  testWidgets('a refunded cash job stays, to be closed at 0.00', (tester) async {
    final office = FakeOffice({'tasks': [codTask(1, cash: '0.00')]});
    await open(tester, office);
    expect(inRow('Customer 1', 'Refunded: submit to close'), findsOneWidget);
    await tick(tester, 'Customer 1');
    expect(splitButton, findsNothing);
    await tap(tester, find.text('Submit QAR 0.00'));
    await tap(tester, find.text('Yes, submit'));
    expect(office.sent.single['one'], 1);
  });

  testWidgets('electronic payments are listed read-only, switched-off methods too', (tester) async {
    await open(
        tester,
        FakeOffice({
          'tasks': [codTask(1)],
          'electronic_items': [
            codPaid(8, {'pos': '20.00', 'link': '30.00'}),
            codPaid(9, {'fawran': '75.00'}, reference: 'FW-9'),
          ],
          'electronic_totals': {
            'fawran': '75.00', 'link': '30.00', 'card': '20.00', 'bank': '0.00', 'atm': '0.00',
          },
        }));
    expect(find.text('Already paid electronically'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsOneWidget);
    expect(find.text('Card / POS QAR 20.00'), findsOneWidget);
    expect(find.text('Payment link QAR 30.00'), findsOneWidget);
    expect(find.text('Fawran QAR 75.00 · Ref FW-9'), findsOneWidget);
    expect(find.text('Total Card / POS'), findsOneWidget);
    expect(find.text('Total Payment link'), findsOneWidget);
    expect(find.text('Total Fawran'), findsOneWidget);
    expect(find.text('Total Bank transfer'), findsNothing);
    expect(
        find.text('These go to the office with your next hand-in. Check them against your orders.'),
        findsOneWidget);
  });

  testWidgets('door refunds come off the button and the dialog', (tester) async {
    final office = FakeOffice({'door_refunds': '50.00', 'tasks': [codTask(1)]},
        result: const CodSubmitResult(tasksSettled: 1, cashSubmitted: '449.50'));
    await open(tester, office);
    expect(find.text('Less refunds you paid at the door QAR 50.00'), findsOneWidget);
    await tick(tester, 'Customer 1');
    await tap(tester, find.text('Submit QAR 450.00'));
    expect(inDialog('Hand in QAR 450.00?'), findsOneWidget);
    expect(inDialog('Less refunds you paid at the door QAR 50.00'), findsOneWidget);
    await tap(tester, find.text('Yes, submit'));
    expect(find.textContaining('Submitted QAR 449.50'), findsOneWidget); // the server's figure
  });

  testWidgets('refunds above the cash: the office owes the driver', (tester) async {
    await open(tester, FakeOffice({'door_refunds': '600.00', 'tasks': [codTask(1)]}));
    await tick(tester, 'Customer 1');
    await tap(tester, find.widgetWithText(FilledButton, 'Submit'));
    expect(inDialog('The office owes you QAR 100.00.'), findsOneWidget);
    expect(inDialog('QAR -'), findsNothing);
    expect(inDialog('all your cash orders'), findsNothing);
    await tap(tester, find.text('Yes, submit'));
    expect(find.textContaining('The office owes you QAR 100.00'), findsOneWidget);
  });

  testWidgets('refunds above the ticked cash: tick the other cash orders first', (tester) async {
    await open(tester,
        FakeOffice({'door_refunds': '600.00', 'tasks': [codTask(1), codTask(2, cash: '50.00')]}));
    const line = 'Your refunds are more than the cash you ticked. '
        'Hand in all your cash orders together.';
    expect(find.text(line), findsNothing);
    await tick(tester, 'Customer 1');
    expect(find.text(line), findsOneWidget);
    final button = find.widgetWithText(FilledButton, 'Tick all cash orders first');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tick(tester, 'Customer 2');
    expect(find.text(line), findsNothing);
    await tap(tester, find.widgetWithText(FilledButton, 'Submit'));
    expect(inDialog('The office owes you QAR 50.00.'), findsOneWidget);
  });

  testWidgets('a refund the office cancelled is added, not taken off', (tester) async {
    await open(tester, FakeOffice({'door_refunds': '-50.00', 'tasks': [codTask(1)]}));
    expect(find.textContaining('Less refunds'), findsNothing);
    expect(find.text('Plus door refunds cancelled by the office QAR 50.00'), findsOneWidget);
    await tick(tester, 'Customer 1');
    await tap(tester, find.text('Submit QAR 550.00'));
    expect(inDialog('Plus door refunds cancelled by the office QAR 50.00'), findsOneWidget);
  });

  testWidgets('says why electronic payments cannot be confirmed yet', (tester) async {
    for (final (api, why) in [
      (MockApiService(cashPending: false, doorRefunds: '50.00'),
          'You cannot confirm yet: refunds you paid at the door (QAR 50.00) are still open. Contact the office.'),
      (MockApiService(cashPending: false, doorRefunds: '-50.00', feeCash: '0.00'),
          'You cannot confirm yet: door refunds cancelled by the office (QAR 50.00) are still open. Contact the office.'),
      (MockApiService(cashPending: false, feeCash: '20.00'),
          'You cannot confirm yet: you still hold QAR 20.00 in cash. Contact the office.'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await open(tester, api);
      expect(find.text('Already paid electronically'), findsOneWidget);
      expect(find.text(why), findsOneWidget);
      expect(find.text('Confirm electronic payments'), findsNothing);
      expect(find.text('All COD settled'), findsNothing);
    }
  });

  testWidgets('nothing can be changed while a hand-in is on its way', (tester) async {
    final office = _SlowSubmit({'tasks': [codTask(1), codTask(2)]});
    await open(tester, office);
    await tick(tester, 'Customer 1');
    await tap(tester, find.text('Submit QAR 500.00'));
    await tester.tap(find.text('Yes, submit'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    for (final row in tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile))) {
      expect(row.onChanged, isNull);
    }
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Select all')).onPressed, isNull);
    await tester.tap(splitButton, warnIfMissed: false);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('How did the customer pay?'), findsNothing);
    await tester.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh();
    expect(office.loads, 1);
    office.gate.complete();
    await tester.pumpAndSettle();
    expect(office.loads, 2);
  });

  testWidgets('a split changes the row, the button, the dialog and what is sent', (tester) async {
    final office = FakeOffice({'tasks': [codTask(1), codTask(2)]});
    await open(tester, office);
    expect(splitButton, findsNothing);
    await tick(tester, 'Customer 1');
    await tap(tester, splitButton);
    expect(find.text('Total to match QAR 500.00'), findsOneWidget);
    expect(save(tester).onPressed, isNull); // nothing electronic yet

    await enterSplit(tester, '300', '150');
    expect(find.text('Left QAR 50.00'), findsOneWidget);
    expect(save(tester).onPressed, isNull);
    await enterSplit(tester, '300', '250');
    expect(find.text('Too much by QAR 50.00'), findsOneWidget);
    expect(save(tester).onPressed, isNull);
    await enterSplit(tester, '0', '500');
    expect(find.text('The cash part must be more than zero.'), findsOneWidget);
    expect(save(tester).onPressed, isNull);
    await enterSplit(tester, '299.999', '200.001');
    expect(find.text('Use a number like 250.00'), findsNWidgets(2));
    expect(save(tester).onPressed, isNull);

    await enterSplit(tester, '300', '200');
    await tap(tester, find.text('Save'));
    expect(inRow('Customer 1', '300.00 QAR'), findsOneWidget);
    expect(inRow('Customer 1', 'Fawran QAR 200.00 already paid'), findsOneWidget);
    expect(find.text('Already paid electronically'), findsNothing); // the server listed nothing
    await tap(tester, find.text('Submit QAR 300.00'));
    expect(inDialog('Hand in QAR 300.00?'), findsOneWidget);
    expect(inDialog('Cash QAR 300.00, Fawran QAR 200.00'), findsOneWidget);
    expect(inDialog('The office can see this change.'), findsOneWidget);
    await tap(tester, find.text('Yes, submit'));
    expect(find.byType(AlertDialog), findsNothing); // the reload after it asks nothing
    expect(office.sent.single, {
      'one': 1, 'method': 'cash', 'split': {'cash': '300.00', 'fawran': '200.00'},
    });
  });

  testWidgets('a split can be undone, and goes when another order is ticked', (tester) async {
    final office = FakeOffice({'tasks': [codTask(1), codTask(2)]});
    await open(tester, office);
    await tick(tester, 'Customer 1');
    Future<void> split() async {
      await tap(tester, splitButton);
      await enterSplit(tester, '300', '200');
      await tap(tester, find.text('Save'));
      expect(find.text('Submit QAR 300.00'), findsOneWidget);
    }

    await split();
    await tap(tester, find.text('Undo'));
    expect(find.text('Submit QAR 500.00'), findsOneWidget);
    await split();
    await tick(tester, 'Customer 2');
    await tap(tester, find.text('Remove split'));
    expect(splitButton, findsNothing);
    await tap(tester, find.text('Submit QAR 1,000.00'));
    expect(inDialog('The office can see this change.'), findsNothing);
    await tap(tester, find.text('Yes, submit'));
    expect(office.sent.single, {'many': [1, 2], 'method': 'cash'});
  });

  testWidgets('asks before a tick, select-all or untick drops a split', (tester) async {
    final office = FakeOffice({'tasks': [codTask(1), codTask(2)]});
    await open(tester, office);
    await tick(tester, 'Customer 1');
    await tap(tester, splitButton);
    await enterSplit(tester, '300', '200');
    await tap(tester, find.text('Save'));

    final changes = [
      () => tick(tester, 'Customer 2'),
      () => tap(tester, find.text('Select all')),
      () => tick(tester, 'Customer 1'),
    ];
    for (final change in changes) {
      await change();
      expect(inDialog('This removes the split on order ORD-1'), findsOneWidget);
      await tap(tester, find.text('Keep split'));
      expect(find.text('1 of 2 selected · QAR 300.00'), findsOneWidget);
      expect(inRow('Customer 1', 'Fawran QAR 200.00 already paid'), findsOneWidget);
    }

    await tap(tester, find.text('Select all'));
    await tap(tester, find.text('Remove split'));
    expect(find.text('2 of 2 selected · QAR 1,000.00'), findsOneWidget);
    await tap(tester, find.text('Clear')); // no split left: nothing to ask
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('0 of 2 selected · QAR 0.00'), findsOneWidget);
  });

  testWidgets('a lone order: Clear asks before dropping its split', (tester) async {
    await open(tester, FakeOffice({'tasks': [codTask(1)]}));
    await tick(tester, 'Customer 1');
    await tap(tester, splitButton);
    await enterSplit(tester, '300', '200');
    await tap(tester, find.text('Save'));
    await tap(tester, find.text('Clear'));
    await tap(tester, find.text('Keep split'));
    expect(find.text('1 of 1 selected · QAR 300.00'), findsOneWidget);
  });

  testWidgets('never says settled while cash or a refund is open', (tester) async {
    for (final (pending, why) in [
      ({'total_pending_cod': '20.00'}, 'you still hold QAR 20.00 in cash'),
      ({'door_refunds': '50.00'}, 'refunds you paid at the door (QAR 50.00) are still open'),
      ({'total_pending_cod': '50.00', 'door_refunds': '-50.00'},
          'door refunds cancelled by the office (QAR 50.00) are still open'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await open(tester, FakeOffice(pending));
      expect(find.text('All COD settled'), findsNothing);
      expect(find.text('Not all settled'), findsOneWidget);
      expect(find.text('Not settled yet: $why. Contact the office.'), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox());
    await open(tester, FakeOffice({'total_pending_cod': '0.00', 'door_refunds': '0.00'}));
    expect(find.text('All COD settled'), findsOneWidget);
  });

  testWidgets('shares the slip of a hand-in while other orders are left', (tester) async {
    final shared = fakeShareSheet();
    await open(tester, MockApiService());
    expect(find.text('Share slip'), findsNothing);
    await tick(tester, 'Michael Davis');
    await tap(tester, find.text('Submit QAR 100.00'));
    await tester.tap(find.text('Yes, submit'));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await shareSlip(tester);
    expect(shared.keys, ['cod-slip-TXN-COD-7.pdf']);
    final text = pdfText(shared.values.single);
    expect(text, contains('Cash handed in 100.00 QAR'));
    expect(text, contains('Total 195.00 QAR'));
    expect(text, isNot(contains('Michael')));
  });

  testWidgets('shares the slip of an electronic confirmation', (tester) async {
    final shared = fakeShareSheet();
    await open(tester, MockApiService(cashPending: false));
    await tap(tester, find.text('Confirm electronic payments'));
    await tester.tap(find.text('Yes, confirm'));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await shareSlip(tester);
    expect(shared.keys.single, startsWith('cod-slip-TXN-COD-CONFIRM-'));
    expect(pdfText(shared.values.single), contains('Electronic payments confirmed'));
  });

  testWidgets('a slip that cannot be made never looks like a failed hand-in', (tester) async {
    final shared = fakeShareSheet();
    final office = _SlipOffice({'tasks': [codTask(1), codTask(2)]},
        after: {'tasks': [codTask(2)]},
        result: const CodSubmitResult(tasksSettled: 1, transactionCode: 'CODD-1'));
    await open(tester, office);
    await tick(tester, 'Customer 1');
    await tap(tester, find.text('Submit QAR 500.00'));
    await tap(tester, find.text('Yes, submit'));

    office.slip = null; // the network is gone
    await shareSlip(tester);
    expect(find.text('Could not share the slip. Your hand-in is not affected.'), findsOneWidget);
    office.slip = handInJson(null); // an older server
    await shareSlip(tester);
    expect(find.text('Could not share the slip. Your hand-in is not affected.'), findsOneWidget);
    expect(shared, isEmpty);

    // The next hand-in is refused: the old slip must not pass for its slip.
    office.refusal = const ApiException(ApiErrorKind.validation, 'No.', statusCode: 400);
    await tick(tester, 'Customer 2');
    await tap(tester, find.text('Submit QAR 500.00'));
    await tap(tester, find.text('Yes, submit'));
    expect(find.text('Share slip'), findsNothing);
  });

  group('a share still being prepared', () {
    /// Hands in order 1 and taps 'Share slip', whose answer then waits.
    Future<_SlipOffice> pendingShare(WidgetTester tester) async {
      final office = _SlipOffice({'tasks': [codTask(1), codTask(2)]},
          after: {'tasks': [codTask(2)]},
          result: const CodSubmitResult(tasksSettled: 1, transactionCode: 'CODD-1'))
        ..slip = handInJson(mixedStatement())
        ..gate = Completer<void>();
      await open(tester, office);
      await tick(tester, 'Customer 1');
      await tap(tester, find.text('Submit QAR 500.00'));
      await tap(tester, find.text('Yes, submit'));
      await tester.pump(const Duration(seconds: 5)); // its message goes
      await tester.pumpAndSettle();
      await tester.tap(shareButton);
      await tester.pump();
      return office;
    }

    /// Hands in order 2. The waiting button spins, so nothing settles before that.
    Future<void> submitNext(WidgetTester tester) async {
      for (final f in [
        find.widgetWithText(CheckboxListTile, 'Customer 2'),
        find.text('Submit QAR 500.00'),
        find.text('Yes, submit'),
      ]) {
        await tester.tap(f);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }
      await tester.pumpAndSettle();
    }

    testWidgets('fails after the next hand-in is refused: the refusal stays', (tester) async {
      final office = await pendingShare(tester);
      office.refusal = const ApiException(ApiErrorKind.validation, 'Refused.', statusCode: 400);
      await submitNext(tester);
      expect(find.text('Refused.'), findsOneWidget);
      office.slip = null;
      office.gate!.complete();
      await tester.pump(const Duration(seconds: 1)); // the driver profile loads
      await tester.pumpAndSettle();
      expect(find.text('Refused.'), findsOneWidget);
      expect(find.textContaining('Could not share'), findsNothing);
    });

    testWidgets('never opens once the next hand-in went through', (tester) async {
      final folder = Directory.systemTemp.createTempSync('share');
      addTearDown(() => folder.deleteSync(recursive: true));
      final newer = File('${folder.path}/cod-slip-CODD-2.pdf')..writeAsStringSync('x');
      final shared = fakeShareSheet(folder: folder);
      final office = await pendingShare(tester);
      office
        ..after = {}
        ..result = const CodSubmitResult(tasksSettled: 1, transactionCode: 'CODD-2');
      await submitNext(tester);
      expect(shareEnabled(tester), isTrue); // a new button, for the new hand-in
      office.gate!.complete();
      await tester.pump(const Duration(seconds: 1)); // the driver profile loads
      await tester.pumpAndSettle();
      expect(shared, isEmpty);
      expect(newer.existsSync(), isTrue); // nor deletes the newer slip
    });

    for (final fails in [false, true]) {
      testWidgets('page left: nothing opens or shows, ${fails ? 'failed' : 'ready'}', (tester) async {
        final shared = fakeShareSheet();
        final office = await pendingShare(tester);
        tester.state<NavigatorState>(find.byType(Navigator)).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Elsewhere'))));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        if (fails) office.slip = null;
        office.gate!.complete();
        await tester.pump(const Duration(seconds: 1)); // the driver profile loads
        await tester.pumpAndSettle();
        expect(find.text('Elsewhere'), findsOneWidget);
        expect(shared, isEmpty);
        expect(find.byType(SnackBar), findsNothing);
      });
    }
  });

  testWidgets('pull-to-refresh asks before it drops a split', (tester) async {
    final office = FakeOffice({'tasks': [codTask(1), codTask(2)]});
    await open(tester, office);
    Future<void> pull() async {
      await tester.fling(find.text('Orders with cash to hand in'), const Offset(0, 600), 1500);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }

    await tick(tester, 'Customer 1');
    await tap(tester, splitButton);
    await enterSplit(tester, '300', '200');
    await tap(tester, find.text('Save'));
    await pull();
    expect(inDialog('This removes the split on order ORD-1'), findsOneWidget);
    await tap(tester, find.text('Keep split'));
    expect(office.loads, 1);
    expect(find.text('Submit QAR 300.00'), findsOneWidget);
    await pull();
    await tap(tester, find.text('Remove split'));
    expect(office.loads, 2);
    expect(find.text('Submit QAR 500.00'), findsOneWidget);
    await pull(); // no split: no question
    await tester.pumpAndSettle();
    expect(office.loads, 3);
  });

  testWidgets('"Not all settled" can be refreshed', (tester) async {
    final office = FakeOffice({'total_pending_cod': '20.00'});
    await open(tester, office);
    office.pending = {'total_pending_cod': '0.00'};
    await tap(tester, find.text('Refresh'));
    expect(find.text('All COD settled'), findsOneWidget);
  });

  testWidgets('a switched-off part is shown, kept and sent with the split', (tester) async {
    final office = FakeOffice({
      'tasks': [codTask(1, cash: '300.00', legs: {'pos': '200.00'})],
    });
    await open(tester, office);
    await tick(tester, 'Customer 1');
    await tap(tester, splitButton);
    expect(field('Card / POS'), findsNothing);
    expect(find.text('Card / POS QAR 200.00'), findsOneWidget);
    expect(tester.widget<TextField>(field('Cash')).controller!.text, '300.00');

    // Saved unchanged: nothing to tell the office.
    await tap(tester, find.text('Save'));
    expect(find.text('Undo'), findsNothing);

    await tap(tester, splitButton);
    await enterSplit(tester, '250', '50');
    await tap(tester, find.text('Save'));
    await tap(tester, find.text('Submit QAR 250.00'));
    expect(inDialog('Cash QAR 250.00, Fawran QAR 50.00, Card / POS QAR 200.00'), findsOneWidget);
    await tap(tester, find.text('Yes, submit'));
    expect(office.sent.single['split'], {'cash': '250.00', 'fawran': '50.00', 'pos': '200.00'});
  });

  testWidgets('only electronic payments: confirms them, no cash handed in', (tester) async {
    await open(tester, MockApiService(cashPending: false));
    expect(find.text('All COD settled'), findsNothing);
    expect(find.text('Fawran QAR 75.00 · Ref FW-011'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Confirm electronic payments'));
    expect(inDialog('No cash is handed in'), findsOneWidget);
    await tester.tap(find.text('Yes, confirm'));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.text('All COD settled'), findsOneWidget);
    expect(find.textContaining('Electronic payments confirmed'), findsOneWidget);
  });

  testWidgets('a refusal is shown as the server sent it', (tester) async {
    const refusal = ApiException(ApiErrorKind.validation, 'Submit your cash jobs first: T4.', statusCode: 400);
    final office = FakeOffice({
      'tasks': [],
      'electronic_items': [
        codPaid(9, {'fawran': '75.00'}),
      ],
    }, refusal: refusal);
    await open(tester, office);
    await tap(tester, find.text('Confirm electronic payments'));
    await tap(tester, find.text('Yes, confirm'));
    expect(find.text('Submit your cash jobs first: T4.'), findsOneWidget);
    expect(find.text('Already paid electronically'), findsOneWidget);
    expect(find.text('Could not load'), findsNothing);
  });

  testWidgets('a list that did not load never says settled or offers to confirm', (tester) async {
    await open(tester, FakeOffice({'tasks': []})..loadError = const ApiException(ApiErrorKind.network, ''));
    expect(find.text('Could not load'), findsOneWidget);
    expect(find.text('Confirm electronic payments'), findsNothing);
    expect(find.text('All COD settled'), findsNothing);
  });

  testWidgets('an older backend looks and submits as before', (tester) async {
    final office = FakeOffice({
      'total_pending_cod': '120.00',
      'tasks': [codTask(1, collected: '120.00', cash: null, total: null, needsHandin: null)],
    });
    await open(tester, office);
    expect(inRow('Customer 1', '120.00 QAR'), findsOneWidget);
    expect(find.text('Already paid electronically'), findsNothing);
    expect(find.textContaining('Less refunds'), findsNothing);
    await tick(tester, 'Customer 1');
    expect(splitButton, findsNothing);
    await tap(tester, find.text('Submit QAR 120.00'));
    await tap(tester, find.text('Yes, submit'));
    expect(office.sent.single, {'one': 1, 'method': 'cash', 'split': null});
    expect(find.textContaining('Submitted QAR 120.00'), findsOneWidget);
  });

  for (final (name, theme) in [('light', ezzyTheme), ('dark', ezzyDarkTheme)]) {
    testWidgets('fits a small phone with large text, $name', (tester) async {
      final paid = [
        codPaid(1, {'pos': '10200.00'}, reference: 'REFERENCE-0123456789'),
        codPaid(9, {'fawran': '10075.00'}),
      ];
      final office = FakeOffice({
        'total_pending_cod': '12300.00',
        'door_refunds': '1050.00',
        'tasks': [
          codTask(1, customer: 'A customer with quite a long name', cash: '12300.00',
              total: '22500.00', legs: {'pos': '10200.00'}),
        ],
        'electronic_items': paid,
        'electronic_totals': {'fawran': '10075.00', 'card': '10200.00'},
      }, after: {
        'electronic_items': paid,
        'electronic_totals': {'fawran': '10075.00', 'card': '10200.00'},
      });
      await open(tester, office, width: 320, textScale: 1.3, theme: theme);
      await tap(tester, find.text('Select all'));
      await tap(tester, splitButton);
      await enterSplit(tester, '12000', '200');
      await enterSplit(tester, '12000.999', '300');
      await enterSplit(tester, '12000', '300');
      await tap(tester, find.text('Save'));
      expect(find.text('Undo'), findsOneWidget);
      await tap(tester, find.text('Submit QAR 10,950.00'));
      await tap(tester, find.text('Yes, submit'));
      await tap(tester, find.text('Confirm electronic payments')); // overflow would throw
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  }
}
