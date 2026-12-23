import '../models/order.dart';
import 'api_exception.dart';
import 'api_service.dart';
import 'mock_api_service.dart';

/// The report is written by the backend, so no AI key is ever inside the app (gap 14).
class ReportService {
  ReportService(this._api);
  final ApiService _api;

  /// The report for one [day]. [completed] may hold other days too: it is only
  /// used when the server cannot be reached.
  Future<String> generate(List<Order> completed, {required DateTime day}) async {
    try {
      return await _api.dailyReport(day);
    } on ApiException catch (e) {
      final own = completed.where((o) {
        final at = o.completedAt?.toLocal();
        return at != null && at.year == day.year && at.month == day.month && at.day == day.day;
      }).toList();
      return '${e.userMessage}\n\nFrom this phone:\n\n${localSummary(own)}';
    }
  }
}
