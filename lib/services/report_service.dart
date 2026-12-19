import 'dart:convert';
import 'package:google_generative_ai/google_generative_ai.dart';
import '../models/order.dart';

/// Pass the key at build time: flutter run --dart-define=GEMINI_API_KEY=xxx
/// WARNING: a key shipped inside an app can be extracted. For production,
/// call Gemini from your backend instead.
const _apiKey = String.fromEnvironment('GEMINI_API_KEY');

class ReportService {
  Future<String> generate(List<Order> completed) async {
    if (completed.isEmpty) {
      return 'No completed orders found to generate a report.';
    }
    if (_apiKey.isEmpty) {
      return _localSummary(completed);
    }
    final prompt = '''
Generate a concise end-of-day report for a delivery driver. Completed (delivered or failed) orders:
${const JsonEncoder.withIndent('  ').convert(completed.map((o) => o.toJson()).toList())}

Summarize: total deliveries attempted, successful, failed, a brief list of failure reasons, and a positive sign-off.
''';
    try {
      final model = GenerativeModel(model: 'gemini-2.5-flash', apiKey: _apiKey);
      final res = await model.generateContent([Content.text(prompt)]);
      return res.text ?? _localSummary(completed);
    } catch (_) {
      return 'Could not reach Gemini. Offline summary:\n\n${_localSummary(completed)}';
    }
  }

  String _localSummary(List<Order> c) {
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
}
