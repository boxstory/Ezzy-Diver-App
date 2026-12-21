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

  Future<SessionStore> authed() async {
    final s = SessionStore();
    await s.save(const AuthSession(
      user: User(id: '5', name: 'A', email: '', role: 'driver'),
      accessToken: 'abc',
    ));
    return s;
  }

  EzzyApiService make(MockClient c, SessionStore s) =>
      EzzyApiService(baseUrl: base, session: s, client: c);

  test('getEarningsSummary issues dashboard + performance GETs and merges', () async {
    final hit = <String>[];
    final client = MockClient((r) async {
      hit.add(r.url.path);
      if (r.url.path.endsWith('/dashboard/')) {
        return http.Response(
            jsonEncode({
              'driver': {'driver_name': 'Alex'},
              'wallet': {'cod_in_hand': '120.00', 'available_credit': '880.00'},
              'today_stats': {'total': 8, 'pending': 2},
              'pending_cod_count': 3,
              'unread_notifications': 4,
            }),
            200);
      }
      return http.Response(
          jsonEncode({
            'period': 'week',
            'total_deliveries': 30,
            'success_rate': 93.3,
            'total_lifetime_earnings': '9000.00',
          }),
          200);
    });
    final s = await make(client, await authed()).getEarningsSummary(period: 'week');
    expect(hit.any((p) => p.endsWith('/dashboard/')), isTrue);
    expect(hit.any((p) => p.contains('performance-metrics')), isTrue);
    expect(s.codInHand, '120.00');
    expect(s.todayTotal, 8);
    expect(s.period, 'week');
    expect(s.totalDeliveries, 30);
    expect(s.totalLifetimeEarnings, '9000.00');
  });

  test('getTransactions parses the wrapped list and sends Token header', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(
          jsonEncode({
            'count': 1,
            'transactions': [
              {'transaction_code': 'TXN1', 'transaction_type': 'earning', 'amount': '12.50'}
            ]
          }),
          200);
    });
    final list = await make(client, await authed()).getTransactions(type: 'earning');
    expect(req.url.path, endsWith('/transactions/'));
    expect(req.url.queryParameters['type'], 'earning');
    expect(req.headers['Authorization'], 'Token abc');
    expect(list.single.amount, '12.50');
  });

  test('getSettlements parses the wrapped list', () async {
    final client = MockClient((r) async => http.Response(
        jsonEncode({
          'count': 1,
          'settlements': [
            {'settlement_code': 'STL1', 'status': 'paid', 'net_amount': '515.00'}
          ]
        }),
        200));
    final list = await make(client, await authed()).getSettlements(status: 'paid');
    expect(list.single.code, 'STL1');
    expect(list.single.netAmount, '515.00');
  });

  test('getNotifications parses feed + unread count', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(
          jsonEncode({
            'unread_count': 1,
            'notifications': [
              {'id': 1, 'title': 'T', 'message': 'M', 'notification_type': 'system', 'is_read': false}
            ]
          }),
          200);
    });
    final page = await make(client, await authed()).getNotifications(unreadOnly: true);
    expect(req.url.path, endsWith('/notifications/'));
    expect(req.url.queryParameters['unread'], '1');
    expect(page.unreadCount, 1);
    expect(page.items.single.title, 'T');
  });

  test('markNotificationsRead posts ids, or nothing for mark-all', () async {
    final bodies = <dynamic>[];
    final client = MockClient((r) async {
      bodies.add(r.body.isEmpty ? null : jsonDecode(r.body));
      return http.Response(jsonEncode({'success': true, 'marked_read': 2}), 200);
    });
    final api = make(client, await authed());
    final n = await api.markNotificationsRead(ids: [1, 2]);
    expect(n, 2);
    expect((bodies.last as Map)['ids'], [1, 2]);
    await api.markNotificationsRead(); // mark-all
    expect((bodies.last as Map).containsKey('ids'), isFalse);
  });

  test('getProfile maps DriverSerializer', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(
          jsonEncode({
            'driver_id': 5,
            'driver_code': 'DRV5',
            'driver_rating': 4.6,
            'driver_availability': 'available',
            'profile': {'first_name': 'Alex', 'last_name': 'Ray', 'email': 'a@x'}
          }),
          200);
    });
    final p = await make(client, await authed()).getProfile();
    expect(req.url.path, endsWith('/profile/'));
    expect(p.name, 'Alex Ray');
    expect(p.availability, 'available');
  });

  test('setAvailability posts status then re-reads profile', () async {
    final paths = <String>[];
    final client = MockClient((r) async {
      paths.add('${r.method} ${r.url.path}');
      if (r.url.path.endsWith('/status/')) {
        return http.Response(
            jsonEncode({'success': true, 'availability': 'on_break'}), 200);
      }
      return http.Response(
          jsonEncode({'driver_id': 5, 'driver_code': 'D', 'driver_availability': 'on_break'}), 200);
    });
    final p = await make(client, await authed()).setAvailability('on_break');
    expect(paths.first, endsWith('/status/'));
    expect(paths.first.startsWith('POST'), isTrue);
    expect(paths.last, endsWith('/profile/'));
    expect(p.availability, 'on_break');
  });
}
