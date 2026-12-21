import 'package:flutter/material.dart';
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
      expect(find.widgetWithText(TextField, 'Delivery code from customer (optional)'), findsOneWidget);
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
}
