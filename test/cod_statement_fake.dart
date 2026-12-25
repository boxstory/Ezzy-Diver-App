import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ezzy_delivery/models/transaction.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';

/// `statement` of a mixed hand-in as the server sends it.
Map<String, dynamic> mixedStatement() => {
      'cash': '430.00',
      'cash_adjustment': '-20.00',
      'total': '1610.50',
      'cash_items': [
        {
          'task_id': 1, 'task_number': 'T1', 'order_number': 'ORD-1',
          'customer_name': 'Michael Davis', 'collected_at': '2026-12-20T08:10:00Z',
          'amount': '250.00',
        },
        {
          'task_id': 2, 'task_number': 'T2', 'order_number': null,
          'customer_name': 'سارة حسن', 'collected_at': null, 'amount': '200.00',
        },
      ],
      'electronic_totals': {
        'fawran': '1120.50', 'link': '40.00', 'card': '20.00', 'bank': '0.00', 'atm': '0.00',
      },
      'electronic_items': [
        {
          'task_id': 3, 'task_number': 'T3', 'order_number': 'ORD-3',
          'customer_name': 'Layla Noor', 'collected_at': '2026-12-20T10:05:00Z',
          'legs': [
            {'method': 'fawran', 'amount': '1120.50', 'reference': '97455512345'},
            {'method': 'pos', 'amount': '20.00', 'reference': ''},
          ],
        },
        {
          'collected_at': '2026-12-20T10:05:00Z',
          'legs': [
            {'method': 'link', 'amount': '40.00', 'reference': ''},
          ],
        },
      ],
    };

/// `statement` of electronic payments confirmed with no cash.
Map<String, dynamic> confirmedStatement() => {
      ...mixedStatement(),
      'cash': '0.00',
      'cash_adjustment': '0.00',
      'cash_items': [],
      'total': '1180.50',
    };

/// A hand-in where the refunds were more than the cash.
Map<String, dynamic> negativeStatement() => {
      ...mixedStatement(),
      'cash': '-1150.00',
      'cash_adjustment': '-1600.00',
      'total': '30.50',
    };

Map<String, dynamic> handInJson(Map<String, dynamic>? statement, {String type = 'cod_deposit'}) => {
      'transaction_code': 'CODD-1',
      'transaction_type': type,
      'transaction_type_display': 'COD Deposit to Admin',
      'amount': statement?['cash'] ?? '25.00',
      'description': 'Cash for Michael Davis',
      'notes': 'Call Layla on 55512345',
      'created_at': '2026-12-20T12:00:00',
      'statement': statement,
    };

/// Serves one transaction, whatever its code.
class StatementApi extends MockApiService {
  StatementApi(this.json);
  final Map<String, dynamic> json;
  @override
  Future<Transaction> getTransaction(String code) async => Transaction.fromJson(json);
}

/// The words printed in a PDF made by the pdf package, page by page as they were
/// drawn: what a reader of the shared file can see.
String pdfText(Uint8List bytes) {
  final raw = latin1.decode(bytes);
  final objects = {
    for (final m in RegExp(r'(\d+) 0 obj(.*?)endobj', dotAll: true).allMatches(raw))
      m[1]!: m[2]!,
  };
  String stream(String object) {
    final start = RegExp(r'stream\r?\n').firstMatch(object)!.end;
    final body = latin1.encode(object.substring(start, object.lastIndexOf('endstream')));
    // The inflater stops at the end of the data, whatever line break follows.
    return object.contains('/FlateDecode') ? latin1.decode(ZLibDecoder().convert(body)) : latin1.decode(body);
  }

  // Font resource name -> {glyph code: character}.
  final fonts = <String, Map<String, String>>{};
  for (final o in objects.entries) {
    final unicode = RegExp(r'/ToUnicode (\d+) 0 R').firstMatch(o.value);
    if (unicode == null) continue;
    fonts['F${o.key}'] = {
      for (final m in RegExp(r'<([0-9A-Fa-f]{4})> <([0-9A-Fa-f]{4})>')
          .allMatches(stream(objects[unicode[1]]!)))
        m[1]!.toLowerCase(): String.fromCharCode(int.parse(m[2]!, radix: 16)),
    };
  }
  final out = StringBuffer();
  for (final o in objects.values) {
    for (final c in RegExp(r'/Contents (?:\[ *)?(\d+) 0 R').allMatches(o)) {
      var font = const <String, String>{};
      for (final m in RegExp(r'/(F\d+) [\d.]+ Tf|<([0-9a-f]+)>').allMatches(stream(objects[c[1]]!))) {
        if (m[1] != null) {
          font = fonts[m[1]] ?? const {};
        } else {
          for (var i = 0; i + 4 <= m[2]!.length; i += 4) {
            out.write(font[m[2]!.substring(i, i + 4)] ?? '?');
          }
          out.write(' ');
        }
      }
    }
  }
  return out.toString();
}

int pdfPages(Uint8List bytes) => RegExp(r'/Type */Page\b').allMatches(latin1.decode(bytes)).length;
