import 'dart:io';
import '../models/order.dart';
import '../models/driver_profile.dart';
import '../models/transaction.dart';
import '../models/settlement.dart';
import '../models/driver_stats.dart';
import '../models/app_notification.dart';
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

  // ---------- Phase 2 demo data ----------

  String _availability = 'available';
  final List<AppNotification> _notifs = _seedNotifs();

  @override
  Future<DriverStats> getEarningsSummary({String period = 'month'}) async {
    await _delay(400);
    return DriverStats.fromDashboard({
      'driver': {'driver_name': 'Alex Ray'},
      'wallet': {
        'cod_in_hand': '320',
        'available_credit': '680',
        'pending_earnings': '145',
        'wallet_usage_pct': 32.0,
        'is_wallet_warning': false,
        'is_wallet_blocked': false,
      },
      'today_stats': {'total': 6, 'completed': 4, 'in_progress': 1, 'pending': 1},
      'pending_cod_count': 2,
      'unread_notifications': _notifs.where((n) => !n.isRead).length,
    }).withPerformance({
      'period': period,
      'total_deliveries': 42,
      'completed_deliveries': 39,
      'failed_deliveries': 3,
      'success_rate': 92.9,
      'customer_rating': 4.7,
      'rating_count': 28,
      'earnings_this_period': '1240',
      'pending_settlement_amount': '145',
      'total_lifetime_earnings': '18650',
    });
  }

  @override
  Future<List<Transaction>> getTransactions({String? type, DateTime? from, DateTime? to}) async {
    await _delay(400);
    final now = DateTime.now();
    return [
      Transaction.fromJson({
        'transaction_code': 'TXN-1001', 'transaction_type': 'earning',
        'transaction_type_display': 'Delivery Earning', 'amount': '25',
        'description': 'Delivery #ORD-007', 'payment_method': 'cash', 'task_number': 'T7',
        'created_at': now.subtract(const Duration(hours: 2)).toIso8601String(),
      }),
      Transaction.fromJson({
        'transaction_code': 'TXN-1000', 'transaction_type': 'bonus',
        'transaction_type_display': 'Bonus', 'amount': '50', 'description': 'Weekend bonus',
        'created_at': now.subtract(const Duration(days: 1)).toIso8601String(),
      }),
    ];
  }

  @override
  Future<List<Settlement>> getSettlements({String? status}) async {
    await _delay(400);
    return [
      Settlement.fromJson({
        'settlement_code': 'STL-2026-12-01', 'status': 'paid', 'status_display': 'Paid',
        'period_start': '2026-12-01', 'period_end': '2026-12-07', 'total_deliveries': 38,
        'gross_earnings': '950', 'deductions': '20', 'bonuses': '100', 'net_amount': '1030',
        'payment_method': 'bank', 'paid_at': '2026-12-09T09:00:00Z',
      }),
    ];
  }

  @override
  Future<NotificationsPage> getNotifications({bool unreadOnly = false}) async {
    await _delay(300);
    final items = unreadOnly ? _notifs.where((n) => !n.isRead).toList() : List.of(_notifs);
    return NotificationsPage(items, unreadCount: _notifs.where((n) => !n.isRead).length);
  }

  @override
  Future<int> markNotificationsRead({List<int>? ids}) async {
    await _delay(200);
    var n = 0;
    for (var i = 0; i < _notifs.length; i++) {
      final hit = ids == null || ids.contains(_notifs[i].id);
      if (hit && !_notifs[i].isRead) {
        _notifs[i] = _notifs[i].copyWith(isRead: true, readAt: DateTime.now());
        n++;
      }
    }
    return n;
  }

  @override
  Future<DriverProfile> getProfile() async {
    await _delay(300);
    return DriverProfile.fromJson({
      'driver_id': 1, 'driver_code': 'DRV1', 'driver_phone': '+97455500001',
      'driver_rating': 4.7, 'driver_rating_count': 28, 'driver_status': 'active',
      'driver_availability': _availability, 'created_at': '2026-01-10T08:00:00Z',
      'profile': {'first_name': 'Alex', 'last_name': 'Ray', 'email': 'driver@3pl.com'},
      'driver_vehicle': [{'id': 1}], 'driver_document': [{'id': 1}, {'id': 2}],
    });
  }

  @override
  Future<DriverProfile> setAvailability(String availability) async {
    await _delay(200);
    _availability = availability;
    return getProfile();
  }

  static List<AppNotification> _seedNotifs() {
    final now = DateTime.now();
    return [
      AppNotification.fromJson({
        'id': 3, 'title': 'New task assigned', 'message': 'Order ORD-002 is ready for pickup',
        'notification_type': 'delivery_assigned', 'related_task_id': 2, 'is_read': false,
        'created_at': now.subtract(const Duration(minutes: 20)).toIso8601String(),
      }),
      AppNotification.fromJson({
        'id': 2, 'title': 'COD reminder', 'message': 'You have 2 COD orders to settle',
        'notification_type': 'cod_collected', 'is_read': false,
        'created_at': now.subtract(const Duration(hours: 5)).toIso8601String(),
      }),
      AppNotification.fromJson({
        'id': 1, 'title': 'Settlement paid', 'message': 'Your weekly settlement has been paid',
        'notification_type': 'earnings_settled', 'is_read': true,
        'created_at': now.subtract(const Duration(days: 2)).toIso8601String(),
      }),
    ];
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
