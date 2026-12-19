import 'package:intl/intl.dart';
import '../models/order.dart';

/// Contract the UI depends on. Implement this against your real backend
/// (REST, Firebase, Supabase...) and swap it in main.dart.
abstract class ApiService {
  Future<User> login(String email, String password);
  Future<List<Order>> getOrders();
  Future<Order> updateOrderStatus(String orderId, OrderStatus status);
  Future<Order> addProofOfDelivery(String orderId, String proof);
  Future<Order> addFailureReason(String orderId, String reason);
  Future<Order> postponeOrder(String orderId, DateTime date, String time);
}

class MockApiService implements ApiService {
  final List<Order> _orders = _seed();

  Future<void> _delay(int ms) => Future.delayed(Duration(milliseconds: ms));

  int _index(String id) {
    final i = _orders.indexWhere((o) => o.id == id);
    if (i == -1) throw Exception('Order not found');
    return i;
  }

  @override
  Future<User> login(String email, String password) async {
    await _delay(800);
    if (email.trim().toLowerCase() == 'driver@3pl.com' && password == 'password123') {
      return const User(id: 'user-1', name: 'Alex Ray', email: 'driver@3pl.com', role: 'driver');
    }
    throw Exception('Invalid credentials');
  }

  @override
  Future<List<Order>> getOrders() async {
    await _delay(800);
    return List.unmodifiable(_orders);
  }

  @override
  Future<Order> updateOrderStatus(String orderId, OrderStatus status) async {
    await _delay(400);
    final i = _index(orderId);
    // Unlike the React version, this does not erase proof/failure data.
    _orders[i] = status.isCompleted
        ? _orders[i].copyWith(status: status, completedAt: DateTime.now())
        : _orders[i].copyWith(status: status, clearCompletedAt: true);
    return _orders[i];
  }

  @override
  Future<Order> addProofOfDelivery(String orderId, String proof) async {
    await _delay(600);
    final i = _index(orderId);
    _orders[i] = _orders[i].copyWith(
        proofOfDelivery: proof, status: OrderStatus.delivered, completedAt: DateTime.now());
    return _orders[i];
  }

  @override
  Future<Order> addFailureReason(String orderId, String reason) async {
    await _delay(400);
    final i = _index(orderId);
    _orders[i] = _orders[i].copyWith(
        failureReason: reason, status: OrderStatus.failed, completedAt: DateTime.now());
    return _orders[i];
  }

  @override
  Future<Order> postponeOrder(String orderId, DateTime date, String time) async {
    await _delay(400);
    final i = _index(orderId);
    // date comes from a local date picker, so no UTC off-by-one-day shift.
    final label = DateFormat('EEEE, MMM d, y').format(date);
    _orders[i] = _orders[i].copyWith(deliveryWindow: '$label at $time', status: OrderStatus.postponed);
    return _orders[i];
  }

  static List<Order> _seed() {
    final now = DateTime.now();
    Order o(String id, String name, String addr, String city, String zip, String win,
            String pAddr, String pWin, OrderStatus s, List<OrderItem> items,
            {DateTime? done, String? reason, String? proof}) =>
        Order(
          id: id, recipientName: name, address: addr, city: city, zipCode: zip,
          deliveryWindow: win, pickupAddress: pAddr, pickupCity: city, pickupZipCode: zip,
          pickupWindow: pWin, status: s, items: items,
          completedAt: done, failureReason: reason, proofOfDelivery: proof,
        );
    return [
      o('ORD-001', 'John Doe', '123 Maple Street', 'Springfield', '12345', '10:00 AM - 12:00 PM',
          '100 Main St', '8:00 AM - 9:00 AM', OrderStatus.pending,
          const [OrderItem('Large Box', 1), OrderItem('Small Envelope', 2)]),
      o('ORD-002', 'Jane Smith', '456 Oak Avenue', 'Springfield', '12345', '11:00 AM - 1:00 PM',
          '200 Commerce Way', '9:00 AM - 10:00 AM', OrderStatus.pending, const [OrderItem('Medium Parcel', 3)]),
      o('ORD-003', 'Peter Jones', '789 Pine Lane', 'Shelbyville', '54321', '1:00 PM - 3:00 PM',
          '300 Industrial Park', '11:00 AM - 12:00 PM', OrderStatus.inProgress, const [OrderItem('Electronics Kit', 1)]),
      o('ORD-004', 'Mary Williams', '101 Birch Road', 'Springfield', '12345', '2:00 PM - 4:00 PM',
          '100 Main St', '12:00 PM - 1:00 PM', OrderStatus.pending, const [OrderItem('Clothing Bag', 1)]),
      o('ORD-005', 'David Brown', '212 Cedar Blvd', 'Shelbyville', '54321', '9:00 AM - 11:00 AM',
          '300 Industrial Park', '7:00 AM - 8:00 AM', OrderStatus.delivered, const [OrderItem('Document Tube', 1)],
          done: now.subtract(const Duration(days: 1)), proof: 'https://i.imgur.com/k8S43dG.jpeg'),
      o('ORD-006', 'Susan Miller', '333 Elm Street', 'Springfield', '12345', 'Yesterday',
          '200 Commerce Way', 'Yesterday', OrderStatus.failed, const [OrderItem('Fragile Vase', 1)],
          done: now.subtract(const Duration(days: 2)),
          reason: 'Recipient was not home to sign for the package. No safe place to leave it.'),
      o('ORD-007', 'Michael Davis', '444 Spruce Way', 'Springfield', '12345', 'Yesterday',
          '100 Main St', 'Yesterday', OrderStatus.delivered, const [OrderItem('Book Set', 1)],
          done: now.subtract(const Duration(days: 1))),
    ];
  }
}
