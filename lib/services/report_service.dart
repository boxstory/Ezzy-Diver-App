import '../models/order.dart';
import 'api_exception.dart';
import 'api_service.dart';
import 'mock_api_service.dart';

/// The report is written by the backend, so no AI key is ever inside the app (gap 14).
class ReportService {
  ReportService(this._api);
  final ApiService _api;

  Future<String> generate(List<Order> completed) async {
    if (completed.isEmpty) return 'No completed orders found to generate a report.';
    try {
      return await _api.dailyReport(DateTime.now());
    } on ApiException catch (e) {
      return 'Could not get the report from the server (${e.userMessage}).\n\nOffline summary:\n\n${localSummary(completed)}';
    }
  }
}
