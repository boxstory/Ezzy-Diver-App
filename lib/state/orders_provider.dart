import 'package:flutter/foundation.dart';
import '../models/order.dart';
import '../services/api_service.dart';

class OrdersProvider extends ChangeNotifier {
  OrdersProvider(this._api);
  final ApiService _api;

  List<Order> orders = [];
  bool isLoading = false;
  String? error;

  List<Order> get assigned => orders.where((o) => o.status.isActive).toList();
  List<Order> get completed => orders.where((o) => o.status.isCompleted).toList();

  Future<void> fetch() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      orders = List.of(await _api.getOrders());
    } catch (_) {
      error = 'Failed to fetch orders.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  void _replace(Order u) {
    orders = [for (final o in orders) o.id == u.id ? u : o];
    notifyListeners();
  }

  Future<void> start(String id) async => _replace(await _api.updateOrderStatus(id, OrderStatus.inProgress));
  Future<void> deliver(String id, String proof) async => _replace(await _api.addProofOfDelivery(id, proof));
  Future<void> fail(String id, String reason) async => _replace(await _api.addFailureReason(id, reason));
  Future<void> postpone(String id, DateTime d, String t) async => _replace(await _api.postponeOrder(id, d, t));
}
