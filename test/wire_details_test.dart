import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:geolocator/geolocator.dart';

import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/models/task_mapper.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/location_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/rest_api_service.dart';
import 'package:ezzy_delivery/services/session_store.dart';
import 'package:ezzy_delivery/widgets/dialogs.dart';

const base = 'http://localhost:8000/api/v1/';

Position _pos() => Position(
      longitude: 51.5,
      latitude: 25.3,
      timestamp: DateTime.utc(2026, 1, 2),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

class _RateLimitedApi extends MockApiService {
  int attempts = 0;
  @override
  Future<void> sendLocation(LocationPing ping) async {
    attempts++;
    throw const ApiException(ApiErrorKind.rateLimited, 'slow down');
  }
}

class _CountingApi extends MockApiService {
  int sent = 0;
  @override
  Future<void> sendLocation(LocationPing ping) async {
    sent++;
  }
}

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

  test('LocationPing.toJson at is UTC and ends in Z', () {
    final utc = LocationPing(1, 2, 3, DateTime.utc(2026, 1, 2, 3, 4, 5));
    expect(utc.toJson()['at'] as String, endsWith('Z'));
    final local = LocationPing(1, 2, 3, DateTime(2026, 1, 2, 3, 4, 5));
    expect(local.toJson()['at'] as String, endsWith('Z'));
  });

  test('postponeWhen accepts a time later today and rejects a past time', () {
    final now = DateTime(2026, 1, 2, 10, 0);
    expect(postponeWhen(now.add(const Duration(hours: 2)), now), isNotNull);
    expect(postponeWhen(now.subtract(const Duration(hours: 1)), now), isNull);
  });

  test('taskToOrder maps customer_city/zone and passes id through verbatim', () {
    final o = taskToOrder({
      'id': 'SEM336-1003-AE155',
      'customer_city': 'Doha',
      'customer_zone': 'Zone 55',
      'dl_task_status': 'assigned',
    });
    expect(o.id, 'SEM336-1003-AE155');
    expect(o.city, 'Doha');
    expect(o.zipCode, 'Zone 55');
  });

  test('RestApiService.getOrders omits blank cursor/from/to and keeps limit', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(jsonEncode({'orders': <dynamic>[], 'nextCursor': null}), 200,
          headers: {'content-type': 'application/json'});
    });
    final session = SessionStore();
    await session.save(const AuthSession(
      user: User(id: '5', name: 'A', email: '', role: 'driver'),
      accessToken: 'abc',
    ));
    final api = RestApiService(baseUrl: base, session: session, client: client);

    await api.getOrders(cursor: '');

    expect(req.url.queryParameters.containsKey('cursor'), isFalse);
    expect(req.url.queryParameters.containsKey('from'), isFalse);
    expect(req.url.queryParameters.containsKey('to'), isFalse);
    expect(req.url.queryParameters['limit'], '50');
  });

  test('LocationService sends at most one ping within the interval', () async {
    final api = _CountingApi();
    final loc = LocationService(api);
    await loc.debugHandlePosition(_pos());
    await loc.debugHandlePosition(_pos());
    expect(api.sent, 1);
  });

  test('LocationService backs off silently after a rateLimited ping', () async {
    final api = _RateLimitedApi();
    final loc = LocationService(api);
    await loc.debugHandlePosition(_pos());
    await loc.debugHandlePosition(_pos());
    expect(api.attempts, 1);
  });
}
