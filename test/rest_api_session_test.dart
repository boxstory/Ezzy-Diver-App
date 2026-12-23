import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/rest_api_service.dart';
import 'package:ezzy_delivery/services/session_store.dart';

/// Session handling on the Bearer orders API (BACKEND_CHANGES.md, Sessions):
/// a *lost* refresh response is retried with the same token rather than
/// signing the driver out; a switched-off account's 401 message is surfaced
/// verbatim and does not trigger a refresh.
const _base = 'http://localhost:8000/api/v1/';

String _sessionBody(String access, String refresh) => jsonEncode({
      'user': {'id': '1', 'name': 'A', 'email': 'a@x.qa', 'role': 'driver'},
      'accessToken': access,
      'refreshToken': refresh,
    });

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

  Future<SessionStore> seeded() async {
    final s = SessionStore.orders();
    await s.save(const AuthSession(
      user: User(id: '1', name: 'A', email: 'a@x.qa', role: 'driver'),
      accessToken: 'acc1',
      refreshToken: 'ref1',
    ));
    return s;
  }

  test('a lost refresh response is retried with the same token, then recovers (no sign-out)', () async {
    var refreshCalls = 0;
    var signedOut = 0;
    final client = MockClient((r) async {
      if (r.url.path.endsWith('auth/refresh')) {
        refreshCalls++;
        // Every attempt must reuse the ORIGINAL refresh token (spec §2e).
        expect((jsonDecode(r.body) as Map)['refreshToken'], 'ref1');
        if (refreshCalls == 1) throw http.ClientException('connection closed'); // response lost
        return http.Response(_sessionBody('acc2', 'ref1'), 200);
      }
      return r.headers['Authorization'] == 'Bearer acc2'
          ? http.Response(jsonEncode({'orders': [], 'nextCursor': null}), 200)
          : http.Response(jsonEncode({'message': 'Your session has expired. Sign in again.'}), 401);
    });
    final api = RestApiService(baseUrl: _base, session: await seeded(), client: client)
      ..refreshRetryBackoff = Duration.zero
      ..onUnauthorized = (_) => signedOut++;

    final page = await api.getOrders();

    expect(page.orders, isEmpty);
    expect(refreshCalls, 2); // lost once, retried with the same token, succeeded
    expect(signedOut, 0);
  });

  test('a persistently lost refresh keeps the session and does not sign out', () async {
    var signedOut = 0;
    final session = await seeded();
    final client = MockClient((r) async {
      if (r.url.path.endsWith('auth/refresh')) throw http.ClientException('still lost');
      return http.Response(jsonEncode({'message': 'Your session has expired. Sign in again.'}), 401);
    });
    final api = RestApiService(baseUrl: _base, session: session, client: client)
      ..refreshRetryBackoff = Duration.zero
      ..onUnauthorized = (_) => signedOut++;

    await expectLater(api.getOrders(),
        throwsA(predicate((e) => e is ApiException && e.kind == ApiErrorKind.unauthorized)));

    expect(signedOut, 0); // never signed out on a lost response
    expect((await session.load())?.refreshToken, 'ref1'); // session kept for the next retry
  });

  test('a switched-off account shows the server message and signs out without refreshing', () async {
    String? shownMessage;
    var signedOut = 0;
    var refreshCalls = 0;
    final session = await seeded();
    final client = MockClient((r) async {
      if (r.url.path.endsWith('auth/refresh')) {
        refreshCalls++;
        return http.Response(_sessionBody('acc2', 'ref2'), 200);
      }
      return http.Response(
          jsonEncode({'message': 'Your account can no longer use the app. Contact operations.'}), 401);
    });
    final api = RestApiService(baseUrl: _base, session: session, client: client)
      ..onUnauthorized = (m) {
        signedOut++;
        shownMessage = m;
      };

    await expectLater(api.getOrders(), throwsA(isA<ApiException>()));

    expect(refreshCalls, 0); // a disabled account is final: never refresh (spec §2c)
    expect(signedOut, 1);
    expect(shownMessage, 'Your account can no longer use the app. Contact operations.');
    expect(await session.load(), isNull); // signed out
  });

  test('an expired-session 401 whose refresh is rejected signs out with the server message', () async {
    String? shownMessage;
    var signedOut = 0;
    final session = await seeded();
    final client = MockClient((r) async {
      if (r.url.path.endsWith('auth/refresh')) {
        return http.Response(jsonEncode({'message': 'Refresh token invalid.'}), 401); // a real verdict
      }
      return http.Response(jsonEncode({'message': 'Your session has expired. Sign in again.'}), 401);
    });
    final api = RestApiService(baseUrl: _base, session: session, client: client)
      ..refreshRetryBackoff = Duration.zero
      ..onUnauthorized = (m) {
        signedOut++;
        shownMessage = m;
      };

    await expectLater(api.getOrders(), throwsA(isA<ApiException>()));

    expect(signedOut, 1);
    expect(shownMessage, 'Your session has expired. Sign in again.');
    expect(await session.load(), isNull);
  });
}
