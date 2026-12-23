import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/session_store.dart';
import 'package:ezzy_delivery/services/ezzy_api_service.dart';
import 'package:ezzy_delivery/services/rest_api_service.dart';

const base = 'http://localhost:8000/api/v1/';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // In-memory stand-in for the platform secure storage.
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

  test('a dropped connection is tried once more for loading, never for a change', () async {
    final sent = <String>[];
    final client = MockClient((r) async {
      sent.add('${r.method} ${r.url.path.split('/v1/').last}');
      throw http.ClientException('Connection closed before full header was received');
    });
    final session = await authedSession();
    final network = throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.network));
    await expectLater(make(client, session).getProfile(), network);
    expect(sent, hasLength(2));

    sent.clear();
    final rest = RestApiService(baseUrl: base, session: session, client: client);
    await expectLater(rest.getOrders(), network);
    expect(sent, hasLength(2));

    sent.clear();
    await expectLater(rest.updateOrderStatus('X-1', OrderStatus.inProgress), network);
    expect(sent, hasLength(1));
  });

  File tempPhoto() {
    final f = File('${Directory.systemTemp.path}/ezzy_test_proof.jpg');
    f.writeAsBytesSync([1, 2, 3]);
    return f;
  }

  test('login posts username/password and stores the token', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(
          jsonEncode({
            'token': 'abc',
            'driver': {
              'driver_id': 5,
              'driver_phone': '+974',
              'profile': {'first_name': 'Alex', 'last_name': 'Ray', 'email': 'a@x'}
            }
          }),
          200);
    });
    final session = SessionStore();
    final s = await make(client, session).login('driver@x', 'pw');
    expect(req.method, 'POST');
    expect(req.url.toString(), '${base}driver/login/');
    expect(jsonDecode(req.body), {'username': 'driver@x', 'password': 'pw'});
    expect(s.accessToken, 'abc');
    expect(s.refreshToken, isNull);
    expect(s.user.id, '5');
    expect(s.user.name, 'Alex Ray');
    expect((await session.load())!.accessToken, 'abc');
  });

  test('getOrders sends a Token header (never Bearer) and parses a bare array', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(
          jsonEncode([
            {'id': 7, 'dl_task_status': 'assigned', 'customer_name': 'A', 'cod_amount': 0}
          ]),
          200);
    });
    final page = await make(client, await authedSession()).getOrders();
    expect(req.url.toString(), '${base}driver/tasks/');
    expect(req.headers['Authorization'], 'Token abc');
    expect(req.headers['Authorization']!.contains('Bearer'), isFalse);
    expect(page.orders.single.id, '7');
    expect(page.nextCursor, isNull);
  });

  test('start posts out_for_delivery to the status endpoint', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(jsonEncode({'task': {'id': 7, 'dl_task_status': 'out_for_delivery'}}), 200);
    });
    final o = await make(client, await authedSession())
        .updateOrderStatus('7', OrderStatus.inProgress);
    expect(req.url.toString(), '${base}driver/tasks/7/status/');
    expect(jsonDecode(req.body), {'status': 'out_for_delivery'});
    expect(o.status, OrderStatus.inProgress);
  });

  test('start escalates to accept then out_for_delivery when the first transition is rejected', () async {
    // A freshly `assigned` task cannot go straight to out_for_delivery: the
    // backend state machine only allows that from `accepted` or later. The
    // adapter must accept first, then retry, rather than drop the Start.
    final posted = <String>[];
    final client = MockClient((r) async {
      final wire = (jsonDecode(r.body) as Map)['status'] as String;
      posted.add(wire);
      if (wire == 'out_for_delivery' && posted.where((s) => s == 'accepted').isEmpty) {
        // First out_for_delivery, before any accept: state machine rejects it.
        return http.Response(
            jsonEncode({'error': 'Driver cannot move task from assigned to out_for_delivery'}), 400);
      }
      return http.Response(
          jsonEncode({'task': {'id': 7, 'dl_task_status': wire}}), 200);
    });
    final o = await make(client, await authedSession())
        .updateOrderStatus('7', OrderStatus.inProgress);
    expect(posted, ['out_for_delivery', 'accepted', 'out_for_delivery']);
    expect(o.status, OrderStatus.inProgress);
  });

  test('start does not escalate on a non-validation error (e.g. 404)', () async {
    final posted = <String>[];
    final client = MockClient((r) async {
      posted.add((jsonDecode(r.body) as Map)['status'] as String);
      return http.Response(jsonEncode({'error': 'Task not found'}), 404);
    });
    final api = make(client, await authedSession());
    await expectLater(
      api.updateOrderStatus('7', OrderStatus.inProgress),
      throwsA(predicate((e) => e is ApiException && e.kind == ApiErrorKind.notFound)),
    );
    expect(posted, ['out_for_delivery']); // no accept retry on a hard failure
  });

  test('deliver posts multipart to complete with payment/refund/gps fields', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(jsonEncode({'task': {'id': 7, 'dl_task_status': 'delivered'}}), 200);
    });
    final o = await make(client, await authedSession()).addProofOfDelivery(
      '7',
      tempPhoto(),
      codCollected: true,
      collectedAmount: '200.00',
      paymentMethod: 'fawran',
      paymentSplit: {'cash': '150.00', 'fawran': '50.00'},
      paymentReference: 'FW-9',
      feeUnpaidReason: 'seller_pays',
      refundPaid: true,
      refundAmount: '120.00',
      lat: 25.28,
      lng: 51.52,
    );
    expect(req.url.toString(), '${base}driver/tasks/7/complete/');
    expect(req.body.contains('name="status"'), isTrue);
    expect(req.body.contains('delivered'), isTrue);
    expect(req.body.contains('cod_collected'), isTrue);
    expect(req.body.contains('name="cod_amount_collected"'), isTrue);
    expect(req.body.contains('200.00'), isTrue);
    expect(req.body.contains('name="payment_method"'), isTrue);
    expect(req.body.contains('fawran'), isTrue);
    expect(req.body.contains('name="payment_split"'), isTrue);
    expect(req.body.contains('name="payment_reference"'), isTrue);
    expect(req.body.contains('FW-9'), isTrue);
    expect(req.body.contains('name="fee_unpaid_reason"'), isTrue);
    expect(req.body.contains('seller_pays'), isTrue);
    expect(req.body.contains('name="refund_paid"'), isTrue);
    expect(req.body.contains('name="refund_amount"'), isTrue);
    expect(req.body.contains('name="latitude"'), isTrue);
    expect(req.body.contains('25.28'), isTrue);
    expect(o.status, OrderStatus.delivered);
  });

  test('COD rejection (400) surfaces a validation ApiException with the message', () async {
    final client = MockClient((r) async =>
        http.Response(jsonEncode({'error': 'This order has COD of 50 QAR. Please confirm COD collection.'}), 400));
    final api = make(client, await authedSession());
    await expectLater(
      api.addProofOfDelivery('7', tempPhoto()),
      throwsA(predicate((e) =>
          e is ApiException && e.kind == ApiErrorKind.validation && e.message.contains('COD'))),
    );
  });

  test('fail posts status=failed with notes to complete', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(jsonEncode({'task': {'id': 7, 'dl_task_status': 'failed'}}), 200);
    });
    final o = await make(client, await authedSession()).addFailureReason('7', 'no answer');
    expect(req.url.toString(), '${base}driver/tasks/7/complete/');
    expect(jsonDecode(req.body), {'status': 'failed', 'notes': 'no answer'});
    expect(o.status, OrderStatus.failed);
  });

  test('fail with a reason code posts reason_code + notes (JSON, no photo)', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(jsonEncode({'task': {'id': 7, 'dl_task_status': 'failed'}}), 200);
    });
    await make(client, await authedSession())
        .addFailureReason('7', 'Nobody answered', reasonCode: 'customer_not_home', lat: 25.1, lng: 51.2);
    final b = jsonDecode(req.body) as Map;
    expect(b['status'], 'failed');
    expect(b['notes'], 'Nobody answered');
    expect(b['reason_code'], 'customer_not_home');
    expect(b['latitude'], 25.1);
    expect(b['longitude'], 51.2);
  });

  test('fail with a photo switches to multipart and sends the photo file', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(jsonEncode({'task': {'id': 7, 'dl_task_status': 'failed'}}), 200);
    });
    await make(client, await authedSession())
        .addFailureReason('7', 'Wrong address', reasonCode: 'wrong_address', photoPath: tempPhoto().path);
    expect(req.url.toString(), '${base}driver/tasks/7/complete/');
    expect(req.headers['content-type']!.contains('multipart/form-data'), isTrue);
    expect(req.body.contains('name="status"'), isTrue);
    expect(req.body.contains('name="reason_code"'), isTrue);
    expect(req.body.contains('wrong_address'), isTrue);
    expect(req.body.contains('name="photo"'), isTrue);
  });

  test('sendLocation posts latitude/longitude/accuracy', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(jsonEncode({'message': 'ok'}), 200);
    });
    await make(client, await authedSession())
        .sendLocation(LocationPing(25.1, 51.2, 8, DateTime.now()));
    expect(req.url.toString(), '${base}driver/location/');
    final b = jsonDecode(req.body) as Map;
    expect(b['latitude'], 25.1);
    expect(b['longitude'], 51.2);
    expect(b['accuracy'], 8.0);
  });

  test('registerDevice posts token/platform to device-token', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(jsonEncode({'success': true}), 200);
    });
    await make(client, await authedSession()).registerDevice('tok', 'android');
    expect(req.url.toString(), '${base}driver/device-token/');
    expect(jsonDecode(req.body), {'token': 'tok', 'platform': 'android'});
  });

  test('401 clears the session and calls onUnauthorized once', () async {
    var called = 0;
    final client = MockClient((r) async => http.Response(jsonEncode({'detail': 'Invalid token.'}), 401));
    final session = await authedSession();
    final api = make(client, session)..onUnauthorized = (_) => called++;
    await expectLater(api.getOrders(), throwsA(isA<ApiException>()));
    expect(called, 1);
    expect(await session.load(), isNull);
  });

  test('postpone throws a friendly not-supported validation error', () async {
    final client = MockClient((r) async => http.Response('', 200));
    final api = make(client, await authedSession());
    await expectLater(
      api.postponeOrder('7', DateTime.now().add(const Duration(days: 1))),
      throwsA(predicate((e) => e is ApiException && e.kind == ApiErrorKind.validation)),
    );
  });

  test('addVehicle POSTs to driver/vehicles/ and parses the created vehicle', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(
          jsonEncode({
            'id': 5, 'vehicle_type': 'Car', 'vehicle_no': 'QA-900',
            'vehicle_model': 'Corolla', 'vehicle_color': 'White', 'vehicle_status': 'active',
          }),
          201);
    });
    final v = await make(client, await authedSession()).addVehicle(
      vehicleType: 'Car', vehicleNo: 'QA-900', vehicleModel: 'Corolla', vehicleColor: 'White',
    );
    expect(req.method, 'POST');
    expect(req.url.toString(), '${base}driver/vehicles/');
    expect(req.headers['Authorization'], 'Token abc');
    expect(jsonDecode(req.body), {
      'vehicle_type': 'Car', 'vehicle_no': 'QA-900',
      'vehicle_model': 'Corolla', 'vehicle_color': 'White', 'vehicle_status': 'active',
    });
    expect(v.id, 5);
    expect(v.vehicleType, 'Car');
  });

  test('updateVehicle PATCHes driver/vehicles/<id>/ with only the given fields', () async {
    late http.Request req;
    final client = MockClient((r) async {
      req = r;
      return http.Response(
          jsonEncode({
            'id': 5, 'vehicle_type': 'Car', 'vehicle_no': 'QA-901', 'vehicle_status': 'inactive',
          }),
          200);
    });
    final v = await make(client, await authedSession())
        .updateVehicle(5, vehicleNo: 'QA-901', vehicleStatus: 'inactive');
    expect(req.method, 'PATCH');
    expect(req.url.toString(), '${base}driver/vehicles/5/');
    expect(jsonDecode(req.body), {'vehicle_no': 'QA-901', 'vehicle_status': 'inactive'});
    expect(v.vehicleNo, 'QA-901');
    expect(v.vehicleStatus, 'inactive');
  });
}
