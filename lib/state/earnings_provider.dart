import 'package:flutter/foundation.dart';
import '../models/driver_stats.dart';
import '../models/transaction.dart';
import '../models/settlement.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';

/// Backs the Earnings screen: wallet/performance summary + transactions +
/// settlements, filtered by [period] (week | month | all).
class EarningsProvider extends ChangeNotifier {
  EarningsProvider(this._api);
  final ApiService _api;

  DriverStats? stats;
  List<Transaction> transactions = const [];
  List<Settlement> settlements = const [];
  String period = 'month';
  bool isLoading = false;
  String? error;

  Future<void> setPeriod(String p) async {
    if (p == period) return;
    period = p;
    await load();
  }

  Future<void> load() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        _api.getEarningsSummary(period: period),
        _api.getTransactions(),
        _api.getSettlements(),
      ]);
      stats = results[0] as DriverStats;
      transactions = results[1] as List<Transaction>;
      settlements = results[2] as List<Settlement>;
    } on ApiException catch (e) {
      error = e.userMessage;
    } catch (_) {
      error = 'Could not load your earnings.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }
}
