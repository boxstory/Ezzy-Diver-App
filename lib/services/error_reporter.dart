import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'api_service.dart';

/// Sends uncaught errors to the backend (gap B13), at most a few per minute,
/// so a crash loop cannot flood the server or drain the battery.
class ErrorReporter {
  static ApiService? _api;
  static final List<DateTime> _recent = [];

  static void install(ApiService api) {
    _api = api;
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      previous?.call(details);
      report(details.exceptionAsString(), details.stack);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      report(error.toString(), stack);
      return true;
    };
  }

  static void report(String message, StackTrace? stack) {
    if (kDebugMode) debugPrint('EZZY error: $message');
    final now = DateTime.now();
    _recent.removeWhere((t) => now.difference(t) > const Duration(minutes: 1));
    if (_recent.length >= 5) return;
    _recent.add(now);
    _api?.reportError(message, stack?.toString()).catchError((_) {});
  }
}
