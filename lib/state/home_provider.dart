import 'package:flutter/foundation.dart';
import '../models/driver_stats.dart';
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
  bool isLoading = false;
  String? error;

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
