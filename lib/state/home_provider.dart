import 'package:flutter/foundation.dart';
import '../models/driver_stats.dart';
import '../models/driver_work.dart';
import '../models/transaction.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';

/// Backs the Home tab: weekly stats summary + a short recent-activity list
/// (built from recent transactions, since the backend has no activity feed).
class HomeProvider extends ChangeNotifier {
  HomeProvider(this._api);
  final ApiService _api;

  DriverStats? stats;
  List<Transaction> recent = const [];

  /// Collections by payment method; null when the server does not send it.
  CashSummary? cash;

  /// Orders with cash to hand in. The dashboard's own count also holds orders paid
  /// fully by Fawran or card, so it is used only when the server sends no cash list.
  int? get ordersToSettle => cash?.handin?.length ?? stats?.pendingCodCount;

  bool isLoading = false;
  String? error;

  /// Forgets the signed-out driver. Does not notify: called before the next screen is built.
  void reset() {
    stats = null;
    recent = const [];
    cash = null;
    error = null;
  }

  Future<void> load() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        _api.getEarningsSummary(period: 'week'),
        _api.getTransactions(),
      ]);
      stats = results[0] as DriverStats;
      recent = (results[1] as List<Transaction>).take(6).toList();
      try {
        cash = await _api.getCashSummary();
      } on ApiException catch (_) {
        // The breakdown is extra: never fail the page for it.
      }
    } on ApiException catch (e) {
      error = e.userMessage;
    } catch (_) {
      error = 'Could not load your dashboard.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }
}
