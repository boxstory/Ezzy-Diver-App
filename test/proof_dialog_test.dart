import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/widgets/dialogs.dart';

Order orderWith({Collect? collect, Refund? refund}) => Order(
      id: 'T1',
      recipientName: 'Alya',
      address: 'West Bay',
      city: 'Doha',
      zipCode: '38',
      deliveryWindow: const TimeWindow(),
      pickupAddress: 'Hub',
      pickupCity: 'Doha',
      pickupZipCode: '1',
      pickupWindow: const TimeWindow(),
      status: OrderStatus.inProgress,
      items: const [],
      collect: collect,
      refund: refund,
    );

// A draft with a photo and a sensible COD baseline; override per test.
ProofDraft draft({
  bool hasCollect = true,
  String fee = '0.00',
  bool hasPhoto = true,
  String amount = '250.00',
  String method = 'cash',
  bool splitEnabled = false,
  Map<String, String> split = const {},
  bool feeCollected = true,
  String? feeUnpaidReason,
}) =>
    ProofDraft(
      hasCollect: hasCollect,
      fee: fee,
      hasPhoto: hasPhoto,
      amount: amount,
      method: method,
      splitEnabled: splitEnabled,
      split: split,
      feeCollected: feeCollected,
      feeUnpaidReason: feeUnpaidReason,
    );

void main() {
  group('ProofDraft gating', () {
    test('no photo never saves', () {
      expect(draft(hasPhoto: false).canSave, isFalse);
    });

    test('non-COD order saves with just a photo', () {
      expect(draft(hasCollect: false, amount: '').canSave, isTrue);
    });

    test('partial payment (collected < collect amount) is allowed', () {
      // collect is 250.00; driver took 100.00 — still savable.
      expect(draft(amount: '100.00').canSave, isTrue);
    });

    test('zero collected on a COD order is not savable', () {
      expect(draft(amount: '0').canSave, isFalse);
      expect(draft(amount: '0.00').canSave, isFalse);
    });

    test('method is required once collected > 0', () {
      expect(draft(amount: '100.00', method: '').canSave, isFalse);
      expect(draft(amount: '100.00', method: 'cash').canSave, isTrue);
    });

    test('a split that does not sum to the collected amount blocks save', () {
      expect(
        draft(amount: '200.00', splitEnabled: true, split: {'cash': '150.00', 'fawran': '40.00'}).canSave,
        isFalse,
      );
      expect(
        draft(amount: '200.00', splitEnabled: true, split: {'cash': '150.00', 'fawran': '50.00'}).canSave,
        isTrue,
      );
    });

    test('a split needs no method of its own: its largest part is the method', () {
      final d = draft(amount: '50.00', method: '', splitEnabled: true, split: {'cash': '20', 'fawran': '30'});
      expect(d.canSave, isTrue);
      expect(d.mainMethod, 'fawran');
      // A tie goes to the first part, as on the server.
      expect(draft(splitEnabled: true, split: {'cash': '125', 'fawran': '125'}).mainMethod, 'cash');
      expect(draft(method: 'fawran').mainMethod, 'fawran');
    });

    test('fee > 0 that was not collected needs an unpaid-fee reason', () {
      expect(draft(fee: '15.00', feeCollected: false, feeUnpaidReason: null).canSave, isFalse);
      expect(draft(fee: '15.00', feeCollected: false, feeUnpaidReason: 'seller_pays').canSave, isTrue);
      // Fee marked collected needs no reason.
      expect(draft(fee: '15.00', feeCollected: true).canSave, isTrue);
    });

    test('invalid amount text is not savable', () {
      expect(draft(amount: 'abc').canSave, isFalse);
      expect(draft(amount: '12.345').canSave, isFalse);
    });
  });

  group('ProofDialog widget', () {
    testWidgets('shows the Collect amount header and an always-present delivery code field',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ProofDialogBody(
            order: orderWith(collect: const Collect(amount: '250.00', cod: '250.00', fee: '0.00')),
            initialPhotoPath: '/tmp/p.jpg',
          ),
        ),
      ));
      await tester.pump();
      expect(find.textContaining('Collect'), findsWidgets);
      expect(find.textContaining('QAR 250.00'), findsWidgets);
      expect(find.widgetWithText(TextField, 'Delivery code (optional)'), findsOneWidget);
    });

    testWidgets('amount field prefills collect.amount (cod + fee), not just cod', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ProofDialogBody(
            order: orderWith(collect: const Collect(amount: '265.00', cod: '250.00', fee: '15.00')),
            initialPhotoPath: '/tmp/p.jpg',
          ),
        ),
      ));
      await tester.pump();
      // The collectable total is 265.00 (250 cod + 15 fee); the field must seed
      // to that, not to the bare 250.00 cod.
      expect(find.widgetWithText(TextField, '265.00'), findsOneWidget);
    });

    testWidgets('zero collected shows the go-to-Fail hint', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ProofDialogBody(
            order: orderWith(collect: const Collect(amount: '250.00', cod: '250.00', fee: '0.00')),
            initialPhotoPath: '/tmp/p.jpg',
            initialAmount: '0',
          ),
        ),
      ));
      await tester.pump();
      expect(find.textContaining('report a failed delivery'), findsOneWidget);
    });
  });

  group('payment choices', () {
    Future<ProofResult? Function()> open(WidgetTester tester, {ProofResult? again}) async {
      tester.view.physicalSize = const Size(400, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final order = orderWith(collect: const Collect(amount: '250.00', cod: '250.00', fee: '0.00'));
      ProofResult? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await Navigator.of(context).push<ProofResult>(MaterialPageRoute(
                builder: (_) => ProofDialogBody(order: order, initialPhotoPath: 'p.jpg', again: again))),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return () => result;
    }

    DropdownButton<String> dropdown(WidgetTester tester) =>
        tester.widget<DropdownButton<String>>(find.byType(DropdownButton<String>));

    List<String?> choices(WidgetTester tester) =>
        [for (final i in dropdown(tester).items!) (i.child as Text).data];

    List<String> splitFields(WidgetTester tester) => [
          for (final f in tester.widgetList<TextField>(find.byType(TextField)))
            if (f.decoration?.labelText case final l?)
              if (l.endsWith(' (QAR)') && l != 'Amount collected (QAR)') l,
        ];

    Future<void> confirm(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(FilledButton, 'Confirm delivery'));
      await tester.pumpAndSettle();
    }

    testWidgets('a new entry offers only the methods that are on', (tester) async {
      await open(tester);
      expect(choices(tester), ['Cash', 'Fawran']);
      await tester.tap(find.byType(Switch));
      await tester.pump();
      expect(splitFields(tester), ['Cash (QAR)', 'Fawran (QAR)']);
    });

    testWidgets('a method that is off stays chosen when the form comes back', (tester) async {
      final result = await open(tester,
          again: const ProofResult('p.jpg', collectedAmount: '250.00', paymentMethod: 'pos'));
      expect(dropdown(tester).value, 'pos');
      expect(choices(tester), ['Cash', 'Fawran', 'Card / POS']);
      await confirm(tester);
      expect(result()?.paymentMethod, 'pos');
    });

    testWidgets('a split part that is off is shown and still counts', (tester) async {
      const split = {'cash': '150.00', 'pos': '100.00'};
      final result = await open(tester,
          again: const ProofResult('p.jpg', collectedAmount: '250.00', paymentMethod: 'cash', paymentSplit: split));
      expect(splitFields(tester), ['Cash (QAR)', 'Fawran (QAR)', 'Card / POS (QAR)']);
      expect(find.widgetWithText(TextField, '100.00'), findsOneWidget);
      expect(find.textContaining('The split must add up'), findsNothing);
      await confirm(tester);
      expect(result()?.paymentSplit, split);
    });

    testWidgets('a payment link is shown, asks for a reference and is sent as link', (tester) async {
      const split = {'cash': '150.00', 'link': '100.00'};
      final result = await open(tester,
          again: const ProofResult('p.jpg', collectedAmount: '250.00', paymentMethod: 'link', paymentSplit: split));
      expect(find.byType(DropdownButton<String>), findsNothing); // the split says how he paid
      expect(splitFields(tester), ['Cash (QAR)', 'Fawran (QAR)', 'Payment link (QAR)']);
      await tester.enterText(find.widgetWithText(TextField, 'Payment reference'), 'LNK-1');
      await confirm(tester);
      expect(result()?.paymentMethod, 'cash'); // the largest part
      expect(result()?.paymentSplit, split);
      expect(result()?.paymentReference, 'LNK-1');
    });

    final reference = find.widgetWithText(TextField, 'Payment reference');

    Future<void> choose(WidgetTester tester, String method) async {
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(method).last);
      await tester.pumpAndSettle();
    }

    /// Cash, with a split of 150 cash and 100 Fawran.
    Future<ProofResult? Function()> openSplit(WidgetTester tester) async {
      final result = await open(tester);
      await choose(tester, 'Cash');
      expect(reference, findsNothing);
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.enterText(find.widgetWithText(TextField, 'Cash (QAR)'), '150');
      await tester.pump();
      expect(reference, findsNothing); // nothing electronic yet
      await tester.enterText(find.widgetWithText(TextField, 'Fawran (QAR)'), '100');
      await tester.pump();
      return result;
    }

    testWidgets('an electronic split part asks for a reference and sends it', (tester) async {
      final result = await openSplit(tester);
      await tester.enterText(reference, 'FW-1');
      await confirm(tester);
      expect(result()?.paymentMethod, 'cash');
      expect(result()?.paymentReference, 'FW-1');
    });

    testWidgets('paid two ways: no payment method is asked for', (tester) async {
      final result = await open(tester);
      expect(find.text('Choose how the customer paid.'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pump();
      expect(find.byType(DropdownButton<String>), findsNothing);
      expect(find.text('Choose how the customer paid.'), findsNothing);
      expect(find.text('The split must add up to the amount collected.'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Cash (QAR)'), '100');
      await tester.enterText(find.widgetWithText(TextField, 'Fawran (QAR)'), '150');
      await tester.pump();
      await confirm(tester);
      expect(result()?.paymentMethod, 'fawran');
      expect(result()?.paymentSplit, {'cash': '100', 'fawran': '150'});
    });

    testWidgets('the reference of a split stays optional', (tester) async {
      final result = await openSplit(tester);
      expect(reference, findsOneWidget);
      await confirm(tester);
      expect(result()?.paymentSplit, {'cash': '150', 'fawran': '100'});
      expect(result()?.paymentReference, isNull);
    });

    testWidgets('split off again with Cash: no leftover reference', (tester) async {
      final result = await openSplit(tester);
      await tester.enterText(reference, 'FW-1');
      await tester.tap(find.byType(Switch));
      await tester.pump();
      expect(reference, findsNothing);
      await confirm(tester);
      expect(result()?.paymentSplit, isNull);
      expect(result()?.paymentReference, isNull);
    });

    testWidgets('a refused method that is off is still offered after a change', (tester) async {
      final result = await open(tester,
          again: const ProofResult('p.jpg', collectedAmount: '250.00', paymentMethod: 'pos'));
      await choose(tester, 'Cash');
      expect(dropdown(tester).value, 'cash');
      expect(choices(tester), ['Cash', 'Fawran', 'Card / POS']);
      await choose(tester, 'Card / POS');
      await confirm(tester);
      expect(result()?.paymentMethod, 'pos');
    });

    testWidgets('a method the split does not know does not crash', (tester) async {
      await open(tester,
          again: const ProofResult('p.jpg',
              collectedAmount: '250.00',
              paymentMethod: 'new',
              paymentSplit: {'cash': '150.00', 'bank': '60.00', 'new': '40.00'}));
      expect(tester.takeException(), isNull);
      expect(splitFields(tester), ['Cash (QAR)', 'Fawran (QAR)', 'Bank transfer (QAR)', 'new (QAR)']);
      expect(find.textContaining('The split must add up'), findsNothing);
    });
  });
}
