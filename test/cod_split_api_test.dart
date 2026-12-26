import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:ezzy_delivery/models/json_utils.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/ezzy_api_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/rest_api_service.dart';
import 'package:ezzy_delivery/services/session_store.dart';

const base = 'http://localhost:8000/api/v1/';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final mem = <String, String>{};
  setUp(() {
    mem.clear();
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
  });

  Future<SessionStore> authedSession() async {
    final s = SessionStore();
    await s.save(const AuthSession(
      user: User(id: '5', name: 'A', email: '', role: 'driver'),
      accessToken: 'abc',
    ));
    return s;
  }

  // The two HTTP services differ only in the trailing slash.
  final services = <String, (ApiService Function(http.Client, SessionStore), String, String)>{
    'ezzy': ((c, s) => EzzyApiService(baseUrl: base, session: s, client: c), '/', 'error'),
    'rest': ((c, s) => RestApiService(baseUrl: base, session: s, client: c), '', 'message'),
  };

  for (final MapEntry(key: name, value: (make, slash, errorKey)) in services.entries) {
    group(name, () {
      late List<http.Request> sent;
      Future<ApiService> api(Object body, [int status = 200]) async {
        sent = [];
        final client = MockClient((r) async {
          sent.add(r);
          return http.Response(jsonEncode(body), status,
              headers: {'content-type': 'application/json'});
        });
        return make(client, await authedSession());
      }

      test('submitCod sends the split', () async {
        final res = await (await api({'cash_submitted': '300.00'}))
            .submitCod(7, paymentSplit: {'cash': '300.00', 'fawran': '200.00'}, notes: 'n');
        expect(jsonDecode(sent.single.body), {
          'task_id': 7,
          'payment_method': 'cash',
          'payment_split': {'cash': '300.00', 'fawran': '200.00'},
          'notes': 'n',
        });
        expect(res.cashSubmitted, '300.00');
      });

      test('submitCod sends no payment_split when there is none', () async {
        final service = await api({});
        await service.submitCod(7);
        await service.submitCod(7, paymentSplit: {});
        for (final r in sent) {
          expect(jsonDecode(r.body), {'task_id': 7, 'payment_method': 'cash'});
        }
        expect(sent.length, 2);
      });

      test('confirmElectronic posts the notes and maps the result', () async {
        final service = await api({
          'transaction_code': 'TXN-C',
          'cash_submitted': '0.00',
          'electronic_totals': {'fawran': '75.00'},
          'electronic_items': [],
          'submitted_at': '2026-12-20T12:00:00Z',
        }, 201);
        final res = await service.confirmElectronic(notes: 'ok');
        expect(sent.single.method, 'POST');
        expect(sent.single.url.toString(), '${base}driver/cod/confirm-electronic$slash');
        expect(jsonDecode(sent.single.body), {'notes': 'ok'});
        expect(res.cashSubmitted, '0.00');
        expect(res.electronicTotals, {'fawran': '75.00'});

        await service.confirmElectronic();
        expect(jsonDecode(sent.last.body), <String, dynamic>{});
      });

      test('a refused confirmation carries the server message', () async {
        final service = await api({errorKey: 'Hand in your cash first'}, 400);
        await expectLater(
            service.confirmElectronic(),
            throwsA(isA<ApiException>()
                .having((e) => e.userMessage, 'message', 'Hand in your cash first')));
      });
    });
  }

  group('mock', () {
    late MockApiService api;
    setUp(() => api = MockApiService());

    test('has a cash+pos job and a Fawran-only payment', () async {
      final p = await api.getPendingCod();
      final mixed = p.tasks.singleWhere((t) => t.legs.isNotEmpty);
      expect(mixed.legs.single.method, 'pos');
      expect(sumMoney([mixed.cashAmount!, mixed.legs.single.amount]),
          sumMoney([mixed.codCollectedAmount]));
      expect(p.tasks.every((t) => t.cashAmount != null), isTrue);
      expect(p.tasks.every((t) => t.needsHandin == true), isTrue);
      expect(p.totalPendingCod, sumMoney(p.tasks.map((t) => t.cashAmount!)));

      final ids = p.tasks.map((t) => t.taskId).toSet();
      final doorOnly = p.electronicItems.singleWhere((i) => !ids.contains(i.taskId));
      expect(doorOnly.legs.single.method, 'fawran');
      expect(p.electronicItems.map((i) => i.taskId), contains(mixed.taskId));
      expect(p.electronicTotals, {
        'fawran': doorOnly.legs.single.amount,
        'link': '0.00',
        'card': mixed.legs.single.amount,
        'bank': '0.00',
        'atm': '0.00',
      });
    });

    test('a submit with a split deposits the cash part and closes electronic money', () async {
      final task = (await api.getPendingCod()).tasks.singleWhere((t) => t.legs.isEmpty);
      final res = await api
          .submitCod(task.taskId, paymentSplit: {'cash': '150.50', 'fawran': '50.00'});
      expect(res.codAmount, task.codCollectedAmount);
      expect(res.cashSubmitted, '150.50');
      expect(res.legs.single.method, 'fawran');
      expect(res.legs.single.amount, '50.00');
      expect(res.electronicTotals['fawran'], '125.00');
      expect(res.electronicTotals['card'], '20.00');
      final after = await api.getPendingCod();
      expect(after.electronicItems, isEmpty);
      expect(after.electronicTotals['fawran'], '0.00');
    });

    test('a submit without a split reports the cash it took', () async {
      final task = (await api.getPendingCod()).tasks.singleWhere((t) => t.legs.isNotEmpty);
      final res = await api.submitCod(task.taskId);
      expect(res.cashSubmitted, task.cashAmount);
      expect(res.legs.single.method, 'pos');
      expect((await api.getPendingCod()).electronicItems, isEmpty);
    });

    test('a bulk submit reports the cash it took and closes electronic money', () async {
      final p = await api.getPendingCod();
      final res = await api.submitCodBulk([for (final t in p.tasks) t.taskId]);
      expect(res.codAmount, '320.50');
      expect(res.cashSubmitted, '300.50');
      expect(res.codInHand, '0.00');
      expect(res.electronicTotals['fawran'], '75.00');
      expect((await api.getPendingCod()).electronicItems, isEmpty);
    });

    test('confirmElectronic refuses while cash is pending', () async {
      await expectLater(api.confirmElectronic(),
          throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.validation)));
      expect((await api.getPendingCod()).electronicItems, isNotEmpty);
    });

    test('confirmElectronic refuses when there is no electronic money', () async {
      // Handing in the cash also closes the electronic payments.
      for (final t in (await api.getPendingCod()).tasks) {
        await api.submitCod(t.taskId);
      }
      await expectLater(
          api.confirmElectronic(),
          throwsA(isA<ApiException>()
              .having((e) => e.kind, 'kind', ApiErrorKind.validation)
              .having((e) => e.message, 'message', contains('no electronic money'))));
    });

    test('a bulk submit that matches no job leaves the electronic items', () async {
      final res = await api.submitCodBulk([999]);
      expect(res.tasksSettled, 0);
      expect(res.electronicTotals, isEmpty);
      expect((await api.getPendingCod()).electronicItems, hasLength(2));
    });
  });
}
