/// Typed API errors (gap 10), so the UI can react properly to each kind.
enum ApiErrorKind {
  /// No connection or DNS failure. Safe to retry later.
  network,

  /// The server took too long. Safe to retry later.
  timeout,

  /// Login missing, wrong or expired. The driver must sign in again.
  unauthorized,

  /// Logged in, but not allowed (e.g. order belongs to another driver).
  forbidden,

  notFound,

  /// Someone else changed the order first (HTTP 409).
  conflict,

  /// The request was rejected as invalid (HTTP 400/422).
  validation,

  /// 5xx. Safe to retry later.
  server,

  unknown,
}

class ApiException implements Exception {
  final ApiErrorKind kind;
  final String message;
  final int? statusCode;
  const ApiException(this.kind, this.message, {this.statusCode});

  /// Whether the offline queue should keep this change and try again.
  bool get isRetryable =>
      kind == ApiErrorKind.network || kind == ApiErrorKind.timeout || kind == ApiErrorKind.server;

  /// Short text suitable for a snackbar.
  String get userMessage => switch (kind) {
        ApiErrorKind.network => 'No internet connection. Your change is saved and will sync later.',
        ApiErrorKind.timeout => 'The server is slow. Your change is saved and will sync later.',
        ApiErrorKind.unauthorized => 'Your session has expired. Please sign in again.',
        ApiErrorKind.forbidden => 'You are not allowed to do that.',
        ApiErrorKind.notFound => 'This order no longer exists.',
        ApiErrorKind.conflict => 'This order was changed by someone else. Refreshing.',
        ApiErrorKind.validation => message,
        ApiErrorKind.server => 'Server problem. Your change is saved and will sync later.',
        ApiErrorKind.unknown => message,
      };

  @override
  String toString() => 'ApiException($kind, $statusCode): $message';
}
