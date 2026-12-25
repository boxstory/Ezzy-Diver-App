import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/transaction.dart';
import 'package:ezzy_delivery/services/cod_slip_pdf.dart';

import 'cod_statement_fake.dart';

void main() {
  final logo = File('assets/images/ezzygo_logo.png').readAsBytesSync();
  ByteData font(String name) =>
      ByteData.sublistView(File('assets/fonts/Inter-$name.ttf').readAsBytesSync());
  final regular = font('Regular');
  final bold = font('Bold');

  Future<Uint8List> build(Map<String, dynamic> statement) => buildCodSlip(
        transaction: Transaction.fromJson(handInJson(statement)),
        driverName: 'Alex Ray',
        logo: logo,
        font: regular,
        boldFont: bold,
      );

  test('prints the statement of a mixed hand-in', () async {
    final bytes = await build(mixedStatement());
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    final text = pdfText(bytes);
    for (final part in [
      'COD settlement slip', 'CODD-1', 'Dec 20, 2026', '12:00', 'Alex Ray',
      'ORD-1 250.00 QAR', 'T2 200.00 QAR', 'Adjustment -20.00 QAR', 'Cash handed in 430.00 QAR',
      'ORD-3', 'Fawran 1,120.50 QAR', 'Card / POS 20.00 QAR', 'Payment link 40.00 QAR',
      'Total Fawran 1,120.50 QAR', 'Total Card / POS 20.00 QAR', 'Total Payment link 40.00 QAR',
      'Total 1,610.50 QAR',
    ]) {
      expect(text, contains(part));
    }
    expect(text, isNot(contains('Bank transfer')));
  });

  test('prints no customer, reference, description or note', () async {
    final text = pdfText(await build(mixedStatement()));
    expect(text, contains('ORD-3')); // the text really was read
    expect(text, isNot(contains('?')));
    for (final private in ['Michael', 'Davis', 'Layla', 'Noor', 'سارة', '555', 'Call', 'Ref']) {
      expect(text, isNot(contains(private)));
    }
  });

  test('a hand-in below zero says who pays', () async {
    final text = pdfText(await build(negativeStatement()));
    expect(text, contains('Cash handed in -1,150.00 QAR'));
    expect(text, contains('Below zero: the office pays the driver QAR 1,150.00.'));
  });

  test('a 0.00 confirmation is not cash handed in', () async {
    final text = pdfText(await build(confirmedStatement()));
    expect(text, contains('Electronic payments confirmed'));
    expect(text, isNot(contains('Cash handed in')));
    expect(text, contains('Total 1,180.50 QAR'));
  });

  test('100 items go over several pages, none lost', () async {
    final s = mixedStatement();
    final paid = (s['electronic_items'] as List).first as Map<String, dynamic>;
    final bytes = await build({
      ...s,
      'cash_items': [for (var i = 0; i < 100; i++) {'order_number': 'CASH-$i', 'amount': '1.00'}],
      'electronic_items': [for (var i = 0; i < 100; i++) {...paid, 'order_number': 'PAID-$i'}],
    });
    expect(pdfPages(bytes), greaterThan(3));
    final text = pdfText(bytes);
    for (var i = 0; i < 100; i++) {
      expect(text, contains('CASH-$i '));
      expect(text, contains('PAID-$i '));
    }
  });

  test('a name the font cannot print is spotted', () {
    expect(canPrint('José Alex', regular), isTrue);
    expect(canPrint('سارة', regular), isFalse);
  });

  test('the file name holds no unsafe characters', () {
    expect(codSlipFileName('CODD-2026_1'), 'cod-slip-CODD-2026_1.pdf');
    expect(codSlipFileName('../a b:*?"<>|\\c'), 'cod-slip-abc.pdf');
  });
}
