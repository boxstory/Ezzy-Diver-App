import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart' show TtfParser;
import 'package:ezzy_delivery/models/transaction.dart';
import 'package:ezzy_delivery/services/cod_slip_pdf.dart';
import 'package:ezzy_delivery/services/cod_slip_share.dart';

import 'cod_statement_fake.dart';

void main() {
  final logo = File('assets/images/ezzygo_logo.png').readAsBytesSync();
  ByteData font(String name) =>
      ByteData.sublistView(File('assets/fonts/Inter-$name.ttf').readAsBytesSync());
  final regular = font('Regular');
  final bold = font('Bold');

  Future<Uint8List> build(Map<String, dynamic> statement, {String method = 'cash'}) => buildCodSlip(
        transaction: Transaction.fromJson({...handInJson(statement), 'payment_method': method}),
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
      'ORD-3', 'Fawran 1,120.50 QAR Ref 97455512345 Card / POS', 'Card / POS 20.00 QAR', 'Payment link 40.00 QAR',
      'Total Fawran 1,120.50 QAR', 'Total Card / POS 20.00 QAR', 'Total Payment link 40.00 QAR',
      'Total 1,610.50 QAR',
    ]) {
      expect(text, contains(part));
    }
    expect(text, isNot(contains('Bank transfer')));
  });

  test('says how the money was handed in, and that the office must check it', () async {
    const last = 'Submitted by the driver. Final after the office checks it.';
    Future<String> withMethod(String method, [Map<String, dynamic>? statement]) async => pdfText(
        await build(statement ?? mixedStatement(), method: method));

    final bank = await withMethod('bank');
    expect(bank, contains('Handed in as Bank transfer'));
    expect(bank, contains(last));
    expect(await withMethod(''), isNot(contains('Handed in as')));
    // The server records a confirmation as cash; no cash was handed in.
    final confirmed = await withMethod('cash', confirmedStatement());
    expect(confirmed, isNot(contains('Handed in as')));
    expect(confirmed, contains(last));
  });

  test('prints no customer, phone, address, description or note', () async {
    // Not sent today; if the server ever does, they must not reach the slip.
    Map<String, dynamic> withContact(Object? item) => {
          ...item as Map<String, dynamic>,
          'customer_phone': '+97433300001', 'customer_address': 'West Bay', 'notes': 'Gate code',
        };
    final s = mixedStatement();
    final text = pdfText(await build({
      ...s,
      'cash_items': (s['cash_items'] as List).map(withContact).toList(),
      'electronic_items': (s['electronic_items'] as List).map(withContact).toList(),
    }));
    expect(text, contains('ORD-3')); // the text really was read
    expect(text, isNot(contains('?')));
    for (final private in [
      'Michael', 'Davis', 'Layla', 'Noor', 'سارة', 'Call', '333', 'West', 'Bay', 'Gate',
    ]) {
      expect(text, isNot(contains(private)));
    }
  });

  test('a reference the font cannot print says where to look; a long one wraps', () async {
    Future<String> withReference(String reference) async {
      final s = mixedStatement();
      final item = (s['electronic_items'] as List).first as Map<String, dynamic>;
      final leg = {'method': 'fawran', 'amount': '20.00', 'reference': reference};
      return pdfText(await build({...s, 'electronic_items': [{...item, 'legs': [leg]}]}));
    }

    final arabic = await withReference('تحويل 123');
    expect(arabic, contains('Ref (see app)'));
    expect(arabic, isNot(contains('123 ')));
    final long = 'W' * 100;
    final text = await withReference(long);
    expect(text, isNot(contains(long))); // over several lines
    expect('W'.allMatches(text).length, 100); // and all of it
  });

  test('old slips are deleted, and only slips', () {
    final dir = Directory.systemTemp.createTempSync('slips');
    addTearDown(() => dir.deleteSync(recursive: true));
    for (final name in ['cod-slip-A.pdf', 'cod-slip-B.pdf', 'other.pdf', 'cod-slip-C.txt']) {
      File('${dir.path}/$name').writeAsStringSync('x');
    }
    deleteOldSlips(dir);
    expect({for (final f in dir.listSync()) f.uri.pathSegments.last}, {'other.pdf', 'cod-slip-C.txt'});
    deleteOldSlips(Directory('${dir.path}/missing')); // no error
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
    final parsed = TtfParser(regular);
    expect(canPrint('José Alex', parsed), isTrue);
    expect(canPrint('سارة', parsed), isFalse);
  });

  test('the file name holds no unsafe characters', () {
    expect(codSlipFileName('CODD-2026_1'), 'cod-slip-CODD-2026_1.pdf');
    expect(codSlipFileName('../a b:*?"<>|\\c'), 'cod-slip-abc.pdf');
  });
}
