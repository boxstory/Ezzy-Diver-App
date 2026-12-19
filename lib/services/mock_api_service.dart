import 'dart:io';
import '../models/order.dart';
import 'api_exception.dart';
import 'api_service.dart';

/// In-memory backend for demos and tests. Used when API_BASE_URL is not set.
class MockApiService implements ApiService {
  @override
  void Function()? onUnauthorized;

  final List<Order> _orders = _seed();

  Future<void> _delay(int ms) => Future.delayed(Duration(milliseconds: ms));

  int _index(String id) {
    final i = _orders.indexWhere((o) => o.id == id);
    if (i == -1) throw const ApiException(ApiErrorKind.notFound, 'Order not found');
    return i;
  }

  /// Last pings, so tests can check location sending.
  final List<LocationPing> pings = [];

  @override
  Future<void> sendLocation(LocationPing ping) async => pings.add(ping);

  @override
  Future<void> registerDevice(String pushToken, String platform) async {}

  @override
  Future<void> reportError(String message, String? stack) async {}

  @override
  Future<AuthSession> login(String email, String password) async {
    await _delay(600);
    if (email.trim().toLowerCase() == 'driver@3pl.com' && password == 'password123') {
      return AuthSession(
        user: const User(id: 'user-1', name: 'Alex Ray', email: 'driver@3pl.com', role: 'driver'),
        accessToken: 'mock-token',
        expiresAt: DateTime.now().add(const Duration(days: 7)),
      );
    }
    throw const ApiException(ApiErrorKind.unauthorized, 'Invalid email or password', statusCode: 401);
  }

  @override
  Future<void> logout() async {}

  @override
  Future<OrdersPage> getOrders({DateTime? from, DateTime? to, String? cursor, int limit = 50}) async {
    await _delay(600);
    return OrdersPage(List.unmodifiable(_orders));
  }

  @override
  Future<Order> updateOrderStatus(String orderId, OrderStatus status) async {
    await _delay(300);
    final i = _index(orderId);
    _orders[i] = status.isCompleted
        ? _orders[i].copyWith(status: status, completedAt: DateTime.now())
        : _orders[i].copyWith(status: status, clearCompletedAt: true);
    return _orders[i];
  }

  @override
  Future<Order> addProofOfDelivery(String orderId, File photo,
      {String? receivedBy,
      String? otp,
      bool codCollected = false,
      int? codAmountCollected,
      String? paymentMethod}) async {
    await _delay(500);
    final i = _index(orderId);
    _orders[i] = _orders[i].copyWith(
        proofOfDelivery: photo.path,
        status: OrderStatus.delivered,
        completedAt: DateTime.now(),
        paymentMethod: paymentMethod);
    return _orders[i];
  }

  @override
  Future<Order> addFailureReason(String orderId, String reason) async {
    await _delay(300);
    final i = _index(orderId);
    _orders[i] = _orders[i].copyWith(
        failureReason: reason, status: OrderStatus.failed, completedAt: DateTime.now());
    return _orders[i];
  }

  @override
  Future<Order> postponeOrder(String orderId, DateTime when) async {
    await _delay(300);
    final i = _index(orderId);
    _orders[i] = _orders[i].copyWith(
      deliveryWindow: TimeWindow(start: when),
      status: OrderStatus.postponed,
    );
    return _orders[i];
  }

  @override
  Future<String> dailyReport(DateTime day) async {
    await _delay(400);
    return localSummary(_orders.where((o) => o.status.isCompleted).toList());
  }

  static List<Order> _seed() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    TimeWindow w(int h1, int h2) =>
        TimeWindow(start: today.add(Duration(hours: h1)), end: today.add(Duration(hours: h2)));
    Order o(String id, String name, String phone, String addr, String city, String zip, TimeWindow win,
            String pAddr, TimeWindow pWin, OrderStatus s, List<OrderItem> items,
            {DateTime? done, String? reason, String? proof}) =>
        Order(
          id: id, recipientName: name, recipientPhone: phone, address: addr, city: city, zipCode: zip,
          deliveryWindow: win, pickupAddress: pAddr, pickupCity: city, pickupZipCode: zip,
          pickupWindow: pWin, status: s, items: items,
          completedAt: done, failureReason: reason, proofOfDelivery: proof,
        );
    const y = TimeWindow(label: 'Yesterday');
    return [
      o('ORD-001', 'John Doe', '+15550000001', '123 Maple Street', 'Springfield', '12345', w(10, 12),
          '100 Main St', w(8, 9), OrderStatus.pending,
          const [OrderItem('Large Box', 1), OrderItem('Small Envelope', 2)]),
      o('ORD-002', 'Jane Smith', '+15550000002', '456 Oak Avenue', 'Springfield', '12345', w(11, 13),
          '200 Commerce Way', w(9, 10), OrderStatus.pending, const [OrderItem('Medium Parcel', 3)]),
      o('ORD-003', 'Peter Jones', '+15550000003', '789 Pine Lane', 'Shelbyville', '54321', w(13, 15),
          '300 Industrial Park', w(11, 12), OrderStatus.inProgress, const [OrderItem('Electronics Kit', 1)]),
      o('ORD-004', 'Mary Williams', '+15550000004', '101 Birch Road', 'Springfield', '12345', w(14, 16),
          '100 Main St', w(12, 13), OrderStatus.pending, const [OrderItem('Clothing Bag', 1)]),
      o('ORD-005', 'David Brown', '+15550000005', '212 Cedar Blvd', 'Shelbyville', '54321', w(9, 11),
          '300 Industrial Park', w(7, 8), OrderStatus.delivered, const [OrderItem('Document Tube', 1)],
          done: now.subtract(const Duration(days: 1)), proof: 'https://i.imgur.com/k8S43dG.jpeg'),
      o('ORD-006', 'Susan Miller', '+15550000006', '333 Elm Street', 'Springfield', '12345', y,
          '200 Commerce Way', y, OrderStatus.failed, const [OrderItem('Fragile Vase', 1)],
          done: now.subtract(const Duration(days: 2)),
          reason: 'Recipient was not home to sign for the package. No safe place to leave it.'),
      o('ORD-007', 'Michael Davis', '+15550000007', '444 Spruce Way', 'Springfield', '12345', y,
          '100 Main St', y, OrderStatus.delivered, const [OrderItem('Book Set', 1)],
          done: now.subtract(const Duration(days: 1))),
    ];
  }
}

/// Plain summary used by the mock and as an offline fallback.
String localSummary(List<Order> c) {
  if (c.isEmpty) return 'No completed orders found to generate a report.';
  final ok = c.where((o) => o.status == OrderStatus.delivered).length;
  final failed = c.where((o) => o.status == OrderStatus.failed).toList();
  final b = StringBuffer()
    ..writeln('Deliveries attempted: ${c.length}')
    ..writeln('Successful: $ok')
    ..writeln('Failed: ${failed.length}');
  for (final o in failed) {
    b.writeln('  - ${o.id}: ${o.failureReason ?? "no reason given"}');
  }
  b.writeln('\nGreat work today!');
  return b.toString();
}
