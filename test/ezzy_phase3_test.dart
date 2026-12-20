import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/session_store.dart';
import 'package:ezzy_delivery/services/ezzy_api_service.dart';

const base = 'http://localhost:8000/api/v1/';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final mem = <String, String>{};
  setUp(() {
    mem.clear();
    const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      final args = (call.arguments as Map?)?.cast<String, dynamic>() ?? {};
      switch (call.method) {
        case 'write':
          mem[args['key'] as String] = args['value'] as String;
          return null;
        case 'read':
          return mem[args['key'] as String];
        case 'delete':
          mem.remove(args['key'] as String);
          return null;
        case 'deleteAll':
          mem.clear();
          return null;
        case 'readAll':
          return Map<String, String>.from(mem);
        case 'containsKey':
          return mem.containsKey(args['key'] as String);
      }
      return null;
    });
  });

  Future<SessionStore> authedSession() async {
    final s = SessionStore();
    await s.save(const AuthSession(
      user: User(id: '5', name: 'A', email: '', role: 'driver'),
      accessToken: 'abc',
    ));
    return s;
  }

  EzzyApiService make(MockClient client, SessionStore session) =>
      EzzyApiService(baseUrl: base, session: session, client: client);

  test('getPendingCod GETs the pending path with a Token header', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(
          jsonEncode({
            'count': 1,
            'total_pending_cod': '120.00',
            'tasks': [
              {'task_id': 7, 'task_number': 'T7', 'cod_collected_amount': '120.00'}
            ],
          }),
          200);
    });
    final p = await make(client, await authedSession()).getPendingCod();
    expect(req.method, 'GET');
    expect(req.url.toString(), '${base}driver/cod/pending/');
    expect(req.headers['Authorization'], 'Token abc');
    expect(p.count, 1);
    expect(p.tasks.single.taskId, 7);
  });

  test('submitCod posts task_id + payment_method (no amount) and maps single shape', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(
          jsonEncode({
            'success': true, 'transaction_code': 'TXN-9', 'task_id': 7, 'task_number': 'T7',
            'cod_amount': '120.00', 'cod_in_hand': '200.00', 'submitted_at': '2026-12-20T09:00:00Z',
          }),
          200);
    });
    final res = await make(client, await authedSession()).submitCod(7, notes: 'ok');
    expect(req.url.toString(), '${base}driver/cod/submit/');
    final body = jsonDecode(req.body) as Map;
    expect(body['task_id'], 7);
    expect(body['payment_method'], 'cash');
    expect(body['notes'], 'ok');
    expect(body.containsKey('amount'), isFalse);
    expect(res.transactionCode, 'TXN-9');
    expect(res.codAmount, '120.00');
    expect(res.tasksSettled, 1);
  });

  test('submitCodBulk posts task_ids and maps bulk shape', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(
          jsonEncode({
            'transaction_code': 'TXN-10', 'submitted_amount': '320.50', 'payment_method': 'bank',
            'cod_in_hand_before': '320.50', 'cod_in_hand_after': '0.00', 'tasks_settled': 2,
            'submitted_at': '2026-12-20T09:05:00Z',
          }),
          201);
    });
    final res = await make(client, await authedSession())
        .submitCodBulk([7, 8], paymentMethod: 'bank');
    expect(req.url.toString(), '${base}driver/cod/submit-bulk/');
    final body = jsonDecode(req.body) as Map;
    expect(body['task_ids'], [7, 8]);
    expect(body['payment_method'], 'bank');
    expect(res.codAmount, '320.50');
    expect(res.codInHand, '0.00');
    expect(res.tasksSettled, 2);
  });

  test('getTransaction GETs the detail path and carries notes', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(
          jsonEncode({'transaction_code': 'TXN-1', 'transaction_type': 'earning', 'amount': '25', 'notes': 'adj'}),
          200);
    });
    final t = await make(client, await authedSession()).getTransaction('TXN-1');
    expect(req.url.toString(), '${base}driver/transactions/TXN-1/');
    expect(t.notes, 'adj');
  });

  test('getSettlement GETs the detail path and carries nested transactions', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(
          jsonEncode({
            'settlement_code': 'STL-1', 'status': 'paid', 'net_amount': '500',
            'total_delivery_charges': '540', 'notes': 'weekly',
            'transactions': [
              {'transaction_code': 'TXN-1', 'transaction_type': 'earning', 'amount': '25'}
            ],
          }),
          200);
    });
    final s = await make(client, await authedSession()).getSettlement('STL-1');
    expect(req.url.toString(), '${base}driver/settlements/STL-1/');
    expect(s.totalDeliveryCharges, '540');
    expect(s.transactions.single.code, 'TXN-1');
  });

  test('getHubBatches parses a bare array', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(
          jsonEncode([
            {'id': 1, 'batch_number': 'B-1', 'status': 'assigned', 'order_count': 2, 'driver_earnings': '45.00'},
            {'id': 2, 'batch_number': 'B-2', 'status': 'accepted', 'order_count': 1, 'driver_earnings': '20.00'},
          ]),
          200);
    });
    final list = await make(client, await authedSession()).getHubBatches();
    expect(req.url.toString(), '${base}driver/hub-batches/');
    expect(list.length, 2);
    expect(list.first.batchNumber, 'B-1');
  });

  test('getHubBatch GETs the detail path with orders', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(
          jsonEncode({
            'id': 3, 'batch_number': 'B-3', 'status': 'assigned', 'order_count': 1,
            'driver_earnings': '15.00', 'notes': 'care',
            'orders': [{'order_number': 'ORD-1', 'customer_name': 'Ali', 'customer_address': 'St 1', 'cod_amount': 120}],
          }),
          200);
    });
    final b = await make(client, await authedSession()).getHubBatch(3);
    expect(req.url.toString(), '${base}driver/hub-batches/3/');
    expect(b.notes, 'care');
    expect(b.orders.single.customerAddress, 'St 1');
  });

  test('acceptHubBatch POSTs the accept path', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(jsonEncode({'success': true, 'status': 'accepted'}), 200);
    });
    await make(client, await authedSession()).acceptHubBatch(3);
    expect(req.method, 'POST');
    expect(req.url.toString(), '${base}driver/hub-batches/3/accept/');
  });

  test('updateHubBatchStatus POSTs status and returns the server status', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(jsonEncode({'success': true, 'status': 'in_progress'}), 200);
    });
    final s = await make(client, await authedSession()).updateHubBatchStatus(3, 'in_progress');
    expect(req.url.toString(), '${base}driver/hub-batches/3/status/');
    expect(jsonDecode(req.body), {'status': 'in_progress'});
    expect(s, 'in_progress');
  });

  test('uploadDocument posts multipart fields and returns action', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(
          jsonEncode({'document_id': 5, 'document_type': 'QID', 'document_no': '123',
            'action': 'created', 'status': 'pending_review', 'message': 'ok'}),
          200);
    });
    final action = await make(client, await authedSession())
        .uploadDocument(documentType: 'QID', documentNo: '123', expiry: '2027-06-30');
    expect(req.method, 'POST');
    expect(req.url.toString(), '${base}driver/documents/upload/');
    expect(req.body.contains('name="document_type"'), isTrue);
    expect(req.body.contains('QID'), isTrue);
    expect(req.body.contains('name="document_no"'), isTrue);
    expect(req.body.contains('name="document_expiry_date"'), isTrue);
    expect(action, 'created');
  });
}
