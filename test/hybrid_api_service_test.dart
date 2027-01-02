import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ezzy_delivery/models/driver_stats.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/google_auth.dart';
import 'package:ezzy_delivery/services/hybrid_api_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/services/session_store.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';

const base = 'http://localhost:8000/api/v1/';
const root = '/api/v1/';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Map<String, dynamic> _session({String access = 'acc1', String refresh = 'ref1', String role = 'driver'}) => {
      'user': {'id': '9', 'name': 'Test Driver', 'email': 't@x.qa', 'role': role, 'phone': ''},
      'accessToken': access,
      'refreshToken': refresh,
      'expiresAt': '2030-01-01T00:00:00Z',
    };

Map<String, dynamic> _order(String id, {String status = 'in_progress'}) => {
      'id': id,
      'recipient': {'name': 'A', 'phone': '+97455555555'},
      'dropoff': {'address': 'Zone 1', 'city': '', 'zip': '1'},
      'pickup': {'address': 'Shop', 'city': '', 'zip': ''},
      'status': status,
      'items': [],
      'collect': {'amount': '75.00', 'cod': '50.00', 'fee': '25.00', 'currency': 'QAR'},
    };

class _RangeApi extends MockApiService {
  DateTime? from, to;
  @override
  Future<OrdersPage> getOrders({DateTime? from, DateTime? to, String? cursor, int limit = 50}) async {
    this.from = from;
    this.to = to;
    return const OrdersPage([], nextCursor: null);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final mem = <String, String>{};
  late List<http.Request> sent;
  late SessionStore orders, wallet;

  setUp(() {
    mem.clear();
    sent = [];
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (call) async {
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
      }
      return null;
    });
    orders = SessionStore.orders();
    wallet = SessionStore();
  });

  HybridApiService make(http.Response Function(http.Request) handler) => HybridApiService(
        baseUrl: base,
        ordersSession: orders,
        walletSession: wallet,
        client: MockClient((r) async {
          sent.add(r);
          final path = r.url.path.substring(root.length);
          if (path == 'auth/login') return _json(_session());
          if (path == 'driver/login/') {
            return _json({'token': 'tok1', 'driver': {'driver_id': 3, 'profile': {}}});
          }
          return handler(r);
        }),
      );

  http.Request to(String path) => sent.lastWhere((r) => r.url.path == '$root$path');

  test('login opens both sessions and keeps them apart', () async {
    final api = make((_) => _json({}));
    await api.login('t@x.qa', 'pw');
    expect(jsonDecode(to('auth/login').body), {'email': 't@x.qa', 'password': 'pw'});
    expect(jsonDecode(to('driver/login/').body), {'username': 't@x.qa', 'password': 'pw'});
    expect((await orders.load())!.accessToken, 'acc1');
    expect((await wallet.load())!.accessToken, 'tok1');
    expect(mem.keys, containsAll(['ezzy_orders_session', 'ezzy_session']));
  });

  test('Google sign-in opens both sessions, and a refused second one leaves none', () async {
    var walletOk = true;
    final api = make((r) {
      if (r.url.path.endsWith('auth/google')) return _json(_session());
      return walletOk
          ? _json({'token': 'tok1', 'driver': {'driver_id': 3, 'profile': {}}})
          : _json({'error': 'Driver account not approved'}, 403);
    });
    await api.loginWithGoogle(const GoogleGrant('gcode', 'ver'));
    expect(jsonDecode(to('auth/google').body), {'code': 'gcode', 'verifier': 'ver'});
    expect(jsonDecode(to('driver/google-login/').body), {'code': 'gcode', 'verifier': 'ver'});
    expect((await orders.load())!.accessToken, 'acc1');
    expect((await wallet.load())!.accessToken, 'tok1');

    walletOk = false;
    await expectLater(api.loginWithGoogle(const GoogleGrant('gcode', 'ver')), throwsA(isA<ApiException>()));
    expect(await orders.load(), isNull);
    expect(await wallet.load(), isNull);
  });

  test('a failed second sign-in leaves no session behind', () async {
    final api = HybridApiService(
      baseUrl: base,
      ordersSession: orders,
      walletSession: wallet,
      client: MockClient((r) async {
        if (r.url.path.endsWith('auth/login')) return _json(_session());
        if (r.url.path.endsWith('driver/login/')) return _json({'error': 'Driver account not approved'}, 403);
        return _json({});
      }),
    );
    await expectLater(
        api.login('t@x.qa', 'pw'),
        throwsA(isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiErrorKind.forbidden)
            .having((e) => e.message, 'message', 'Driver account not approved')));
    expect(await orders.load(), isNull);
    expect(await wallet.load(), isNull);
  });

  test('orders use Bearer and the wallet uses Token', () async {
    final api = make((r) => r.url.path.endsWith('driver/orders')
        ? _json({'orders': [_order('DLT-20261221-0014')], 'nextCursor': null})
        : _json({'count': 0, 'total_pending_cod': '0.00', 'tasks': []}));
    await api.login('t@x.qa', 'pw');
    final page = await api.getOrders();
    await api.getPendingCod();
    expect(page.orders.single.id, 'DLT-20261221-0014');
    expect(page.orders.single.collect!.amount, '75.00');
    expect(page.orders.single.collect!.fee, '25.00');
    expect(to('driver/orders').headers['Authorization'], 'Bearer acc1');
    expect(to('driver/cod/pending/').headers['Authorization'], 'Token tok1');
  });

  test('delivery sends split, reference, code and GPS under the server names', () async {
    final photo = File('${Directory.systemTemp.createTempSync().path}/p.jpg')..writeAsBytesSync([1, 2, 3]);
    final api = make((_) => _json(_order('DLT-1', status: 'delivered')));
    await api.login('t@x.qa', 'pw');
    final o = await api.addProofOfDelivery('DLT-1', photo,
        otp: '1234',
        codCollected: true,
        collectedAmount: '75.00',
        paymentMethod: 'pos',
        paymentSplit: {'cash': '25.00', 'pos': '50.00'},
        paymentReference: 'REF9',
        lat: 25.3,
        lng: 51.5);
    final body = to('orders/DLT-1/proof').body;
    void field(String name, String value) => expect(
        RegExp('name="$name"\r\n(?:[^\r\n]+\r\n)*\r\n${RegExp.escape(value)}\r\n').hasMatch(body), isTrue,
        reason: name);
    field('otp', '1234');
    field('collectedAmount', '75.00');
    field('paymentMethod', 'pos');
    field('paymentSplit', '{"cash":"25.00","pos":"50.00"}');
    field('paymentReference', 'REF9');
    field('lat', '25.3');
    field('lng', '51.5');
    expect(o.status, OrderStatus.delivered);
  });

  test('a wrong delivery code shows the server message', () async {
    final photo = File('${Directory.systemTemp.createTempSync().path}/p.jpg')..writeAsBytesSync([1]);
    final api = make((_) => _json({'message': 'Wrong delivery code.'}, 422));
    await api.login('t@x.qa', 'pw');
    await expectLater(
        api.addProofOfDelivery('DLT-1', photo, otp: '0'),
        throwsA(isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiErrorKind.validation)
            .having((e) => e.userMessage, 'userMessage', 'Wrong delivery code.')));
  });

  test('fail and postpone reach the orders API', () async {
    final api = make((_) => _json(_order('DLT-1')));
    await api.login('t@x.qa', 'pw');
    await api.addFailureReason('DLT-1', 'Nobody home', reasonCode: 'customer_not_home');
    expect(jsonDecode(to('orders/DLT-1/fail').body),
        {'reason': 'Nobody home', 'reasonCode': 'customer_not_home'});
    await api.postponeOrder('DLT-1', DateTime.utc(2027, 1, 2, 9));
    expect(jsonDecode(to('orders/DLT-1/postpone').body), {'scheduledAt': '2027-01-02T09:00:00.000Z'});
  });

  test('a change saved under an old numeric id is still sent', () async {
    final api = make((r) => r.url.path.endsWith('driver/tasks/14/')
        ? _json({'id': 14, 'dl_task_number': 'DLT-20261221-0014'})
        : _json(_order('DLT-20261221-0014')));
    await api.login('t@x.qa', 'pw');
    final queue = OfflineQueue();
    await queue.add('14', 'start', {});
    final r = await queue.flush(api);
    expect(r.rejected, isEmpty);
    expect(r.synced.single.id, 'DLT-20261221-0014');
    expect(to('orders/DLT-20261221-0014/status').headers['Authorization'], 'Bearer acc1');
  });

  test('an expired access token is refreshed without signing out', () async {
    var lost = 0;
    final api = make((r) {
      if (r.url.path.endsWith('auth/refresh')) return _json(_session(access: 'acc2', refresh: 'ref2'));
      return r.headers['Authorization'] == 'Bearer acc2'
          ? _json({'orders': [], 'nextCursor': null})
          : _json({'message': 'Your session has expired. Sign in again.'}, 401);
    })
      ..onUnauthorized = (_) => lost++;
    await api.login('t@x.qa', 'pw');
    await api.getOrders();
    expect(lost, 0);
    expect((await orders.load())!.refreshToken, 'ref2');
    expect((await wallet.load())!.accessToken, 'tok1');
  });

  test('losing the wallet session ends both', () async {
    var lost = 0;
    final api = make((_) => _json({'detail': 'Invalid token.'}, 401))..onUnauthorized = (_) => lost++;
    await api.login('t@x.qa', 'pw');
    await expectLater(api.getProfile(), throwsA(isA<ApiException>()));
    await Future<void>.delayed(Duration.zero);
    expect(lost, 1);
    expect(await orders.load(), isNull);
    expect(await wallet.load(), isNull);
  });

  test('logout ends both sessions without an expired-session message', () async {
    var lost = 0;
    final api = make((_) => _json({'message': 'no'}, 401))..onUnauthorized = (_) => lost++;
    await api.login('t@x.qa', 'pw');
    await api.logout();
    expect(to('auth/logout').headers['Authorization'], 'Bearer acc1');
    expect(to('driver/logout/').headers['Authorization'], 'Token tok1');
    expect(lost, 0);
    expect(mem, isEmpty);
  });

  test('open jobs come from the orders API and are taken by numeric id', () async {
    final api = make((r) => r.url.path.endsWith('driver/jobs')
        ? _json({
            'total': 1,
            'jobs': [
              {'taskId': 31, 'seller': 'Gooey', 'order': _order('DLT-31', status: 'pending')}
            ]
          })
        : _json({'message': 'ok'}));
    await api.login('t@x.qa', 'pw');
    final job = (await api.getOpenJobs()).single;
    expect(job.seller, 'Gooey');
    expect(job.order.collect!.amount, '75.00');
    await api.takeJob(job.taskId);
    expect(to('driver/jobs').headers['Authorization'], 'Bearer acc1');
    expect(to('driver/tasks/31/accept/').headers['Authorization'], 'Token tok1');
  });

  test('returns and the cash split are read as sent', () async {
    final api = make((r) => r.url.path.endsWith('driver/returns')
        ? _json({
            'returns': [
              {'id': 'DLT-9', 'reason': 'failed', 'returnTo': 'Hub', 'dueAt': '2026-12-20T09:00:00Z', 'overdue': true}
            ]
          })
        : _json({
            'since': null,
            'cash': {'amount': '120.50', 'orders': 2},
            'fawran': {'amount': '0.00', 'orders': 0},
            'card': {'amount': '30.00', 'orders': 1},
            'prepaid': {'amount': '0.00', 'orders': 4},
            'total': '150.50',
          }));
    await api.login('t@x.qa', 'pw');
    final parcel = (await api.getParcelsToReturn()).single;
    expect(parcel.overdue, isTrue);
    expect(parcel.returnTo, 'Hub');
    final cash = (await api.getCashSummary())!;
    expect(cash.cash.amount, '120.50');
    expect(cash.prepaid.orders, 4);
    expect(cash.total, '150.50');
  });

  test('Settle COD lists the cash part only', () async {
    final api = make((r) => r.url.path.endsWith('driver/cash')
        ? _json({'handin': {'1': '14747.00', '2': '897.00'}})
        : _json({
            'count': 3,
            'total_pending_cod': '15644.00',
            'tasks': [
              {'task_id': 1, 'task_number': 'A', 'cod_collected_amount': '14747.00'},
              {'task_id': 2, 'task_number': 'B', 'cod_collected_amount': '10897.00'},
              {'task_id': 3, 'task_number': 'C', 'cod_collected_amount': '50.00'},
            ],
          }));
    await api.login('t@x.qa', 'pw');
    final pending = await api.getPendingCod();
    expect(pending.tasks.map((t) => t.codCollectedAmount), ['14747.00', '897.00']);
    expect(pending.totalPendingCod, '15644.00');
  });

  test('Settle COD uses the cash amounts the server sends, with no second lookup', () async {
    final api = make((_) => _json({
          'count': 3,
          'total_pending_cod': '150.00',
          'tasks': [
            {'task_id': 1, 'task_number': 'A', 'cod_collected_amount': '100.00', 'cash_amount': '100.00'},
            {'task_id': 2, 'task_number': 'B', 'cod_collected_amount': '80.00', 'cash_amount': '50.00'},
            {'task_id': 3, 'task_number': 'C', 'cod_collected_amount': '30.00', 'cash_amount': '0.00'},
          ],
          'electronic_items': [
            {'task_id': 3, 'legs': [{'method': 'fawran', 'amount': '30.00'}]},
          ],
          'electronic_totals': {'fawran': '30.00'},
        }));
    await api.login('t@x.qa', 'pw');
    final pending = await api.getPendingCod();
    expect(pending.tasks.map((t) => t.taskId), [1, 2]);
    expect(pending.tasks.map((t) => t.codCollectedAmount), ['100.00', '50.00']);
    expect(pending.count, 2);
    expect(pending.totalPendingCod, '150.00');
    expect(pending.electronicItems.single.taskId, 3);
    expect(pending.electronicTotals, {'fawran': '30.00'});
    expect(sent.where((r) => r.url.path.endsWith('driver/cash')), isEmpty);
  });

  test('a cash amount missing on any job falls back to the hand-in lookup', () async {
    final api = make((r) => r.url.path.endsWith('driver/cash')
        ? _json({'handin': {'1': '60.00', '2': '70.00'}})
        : _json({
            'count': 2,
            'total_pending_cod': '130.00',
            'tasks': [
              {'task_id': 1, 'task_number': 'A', 'cod_collected_amount': '100.00', 'cash_amount': '0.00'},
              {'task_id': 2, 'task_number': 'B', 'cod_collected_amount': '80.00'},
            ],
          }));
    await api.login('t@x.qa', 'pw');
    final pending = await api.getPendingCod();
    expect(pending.tasks.map((t) => t.codCollectedAmount), ['60.00', '70.00']);
    expect(to('driver/cash').method, 'GET');
  });

  Map<String, dynamic> job(int id, String cash, [Object? needsHandin]) => {
        'task_id': id,
        'task_number': 'T$id',
        'cod_collected_amount': '80.00',
        'cash_amount': cash,
        if (needsHandin != null) 'needs_handin': needsHandin,
      };

  test('needs_handin decides which jobs are handed in, whatever their cash', () async {
    final api = make((_) => _json({
          'tasks': [
            job(1, '0.00', true), // refunded in full: still has to be closed
            job(2, '40.00', false),
            job(3, '0.00'),
            job(4, '40.00'),
          ],
        }));
    await api.login('t@x.qa', 'pw');
    final pending = await api.getPendingCod();
    expect(pending.tasks.map((t) => t.taskId), [1, 4]);
    expect(pending.tasks.map((t) => t.codCollectedAmount), ['0.00', '40.00']);
    expect(pending.tasks.first.needsHandin, isTrue);
    expect(pending.count, 2);
    expect(sent.where((r) => r.url.path.endsWith('driver/cash')), isEmpty);
  });

  test('a malformed cash amount falls back to the hand-in lookup', () async {
    final api = make((r) => r.url.path.endsWith('driver/cash')
        ? _json({'handin': {'1': '60.00'}})
        : _json({
            'tasks': [job(1, 'abc', true), job(2, '40.00', true)],
          }));
    await api.login('t@x.qa', 'pw');
    final pending = await api.getPendingCod();
    expect(pending.tasks.map((t) => t.codCollectedAmount), ['60.00']);
    expect(to('driver/cash').method, 'GET');
  });

  test('with no jobs to hand in, the electronic items are still listed', () async {
    final api = make((_) => _json({
          'count': 0,
          'tasks': [],
          'electronic_items': [
            {'task_id': 3, 'legs': [{'method': 'fawran', 'amount': '30.00'}]},
          ],
          'electronic_totals': {'fawran': '30.00'},
        }));
    await api.login('t@x.qa', 'pw');
    final pending = await api.getPendingCod();
    expect(pending.tasks, isEmpty);
    expect(pending.electronicItems.single.taskId, 3);
    expect(pending.electronicTotals, {'fawran': '30.00'});
  });

  test('a split and a confirmation go to the wallet API', () async {
    final api = make((r) => _json({'transaction_code': 'TXN-1'}));
    await api.login('t@x.qa', 'pw');
    await api.submitCod(7, paymentSplit: {'cash': '300.00', 'fawran': '200.00'});
    expect(jsonDecode(to('driver/cod/submit/').body)['payment_split'],
        {'cash': '300.00', 'fawran': '200.00'});
    expect((await api.confirmElectronic(notes: 'ok')).transactionCode, 'TXN-1');
    expect(to('driver/cod/confirm-electronic/').headers['Authorization'], 'Token tok1');
  });

  test('weekly figures count finished jobs only', () {
    const s = DriverStats(totalDeliveries: 6, completedDeliveries: 4, successRate: 66.7);
    expect(s.finishedDeliveries, 4);
    expect(s.finishedSuccessRate, 100);
    expect(const DriverStats().finishedSuccessRate, 0);
  });

  test('the order list asks for later jobs too', () async {
    final api = _RangeApi();
    final p = OrdersProvider(api, OfflineQueue());
    await p.fetch();
    expect(api.from!.isBefore(DateTime.now()), isTrue);
    expect(api.to!.isAfter(DateTime.now().add(const Duration(days: 50))), isTrue);
    p.dispose();
  });
}
