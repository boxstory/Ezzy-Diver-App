import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/ezzy_api_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/services/session_store.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';

Order activeOrder() => Order(
      id: 'ORD-X',
      recipientName: 'A',
      address: 'Doha',
      city: 'Doha',
      zipCode: '1',
      deliveryWindow: const TimeWindow(),
      pickupAddress: 'Hub',
      pickupCity: 'Doha',
      pickupZipCode: '1',
      pickupWindow: const TimeWindow(),
      status: OrderStatus.inProgress,
      items: const [],
      collect: const Collect(amount: '250.00', cod: '250.00', fee: '0.00'),
    );

/// Mock whose deliver outcome and server-order list are scriptable.
class _ScriptApi extends MockApiService {
  _ScriptApi();
  List<Order> serverOrders = [activeOrder()];
  ApiException? deliverError;

  @override
  Future<OrdersPage> getOrders({DateTime? from, DateTime? to, String? cursor, int limit = 50}) async =>
      OrdersPage(List.of(serverOrders));

  @override
  Future<Order> addProofOfDelivery(String orderId, File photo,
      {String? receivedBy,
      String? otp,
      bool codCollected = false,
      String? collectedAmount,
      String? paymentMethod,
      Map<String, String>? paymentSplit,
      String? paymentReference,
      String? feeUnpaidReason,
      bool refundPaid = false,
      String? refundAmount,
      String? signaturePath,
      double? lat,
      double? lng}) async {
    if (deliverError != null) throw deliverError!;
    // Idempotent success: the order is already delivered.
    return activeOrder().copyWith(status: OrderStatus.delivered, completedAt: DateTime.now());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('userMessage returns the server message verbatim for 403/409/422/429', () {
    expect(const ApiException(ApiErrorKind.forbidden, 'This order is not assigned to you.').userMessage,
        'This order is not assigned to you.');
    expect(const ApiException(ApiErrorKind.conflict, 'The office changed this order. Refresh and try again.').userMessage,
        'The office changed this order. Refresh and try again.');
    expect(const ApiException(ApiErrorKind.validation, 'COD cannot exceed 110%.').userMessage,
        'COD cannot exceed 110%.');
    expect(const ApiException(ApiErrorKind.rateLimited, 'Too many attempts. Try again in a minute.').userMessage,
        'Too many attempts. Try again in a minute.');
  });

  test('rateLimited is not retryable', () {
    expect(const ApiException(ApiErrorKind.rateLimited, 'x').isRetryable, isFalse);
  });

  group('EzzyApiService 429 mapping', () {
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

    test('429 maps to rateLimited with the server message', () async {
      final client = MockClient((r) async =>
          http.Response('{"message":"Too many attempts. Try again in a minute."}', 429));
      final session = SessionStore();
      await session.save(const AuthSession(
          user: User(id: '5', name: 'A', email: '', role: 'driver'), accessToken: 'abc'));
      final api = EzzyApiService(baseUrl: 'http://localhost:8000/api/v1/', session: session, client: client);
      await expectLater(
        api.getOrders(),
        throwsA(predicate((e) =>
            e is ApiException &&
            e.kind == ApiErrorKind.rateLimited &&
            !e.isRetryable &&
            e.message.contains('Too many attempts'))),
      );
    });
  });

  group('OrdersProvider drop rules', () {
    Future<OrdersProvider> seeded(_ScriptApi api) async {
      final p = OrdersProvider(api, OfflineQueue());
      await p.fetch();
      expect(p.orders.map((o) => o.id), contains('ORD-X'));
      return p;
    }

    test('deliver 403 removes the order and emits the server message', () async {
      final api = _ScriptApi()..deliverError = const ApiException(ApiErrorKind.forbidden, 'Not your order.');
      final p = await seeded(api);
      final messages = <String>[];
      p.messages.listen(messages.add);
      api.serverOrders = []; // server no longer returns it
      await p.deliver('ORD-X', File('x.jpg'), collectedAmount: '250.00', paymentMethod: 'cash', codCollected: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(p.orders.where((o) => o.id == 'ORD-X'), isEmpty);
      expect(messages, contains('Not your order.'));
    });

    test('deliver 409 "cancelled" removes the order', () async {
      final api = _ScriptApi()
        ..deliverError = const ApiException(ApiErrorKind.conflict, 'This order was cancelled.');
      final p = await seeded(api);
      api.serverOrders = [];
      await p.deliver('ORD-X', File('x.jpg'), collectedAmount: '250.00', paymentMethod: 'cash', codCollected: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(p.orders.where((o) => o.id == 'ORD-X'), isEmpty);
    });

    test('deliver 404 "Order not found." removes the order and reloads (spec §256)', () async {
      final api = _ScriptApi()..deliverError = const ApiException(ApiErrorKind.notFound, 'Order not found.');
      final p = await seeded(api);
      final messages = <String>[];
      p.messages.listen(messages.add);
      api.serverOrders = []; // server no longer returns it
      await p.deliver('ORD-X', File('x.jpg'), collectedAmount: '250.00', paymentMethod: 'cash', codCollected: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(p.orders.where((o) => o.id == 'ORD-X'), isEmpty);
      expect(messages, contains('Order not found.'));
    });

    test('deliver 409 "office changed" keeps the order in the list', () async {
      final api = _ScriptApi()
        ..deliverError =
            const ApiException(ApiErrorKind.conflict, 'The office changed this order. Refresh and try again.');
      final p = await seeded(api);
      await p.deliver('ORD-X', File('x.jpg'), collectedAmount: '250.00', paymentMethod: 'cash', codCollected: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(p.orders.where((o) => o.id == 'ORD-X'), isNotEmpty);
    });

    test('deliver 200 on an already-delivered retry succeeds without a rollback', () async {
      final api = _ScriptApi(); // no error → idempotent 200
      final p = await seeded(api);
      final messages = <String>[];
      p.messages.listen(messages.add);
      await p.deliver('ORD-X', File('x.jpg'), collectedAmount: '250.00', paymentMethod: 'cash', codCollected: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final o = p.orders.firstWhere((o) => o.id == 'ORD-X');
      expect(o.status, OrderStatus.delivered);
      expect(messages, isEmpty);
    });
  });
}
