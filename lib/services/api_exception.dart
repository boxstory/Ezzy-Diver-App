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

  /// Too many requests (HTTP 429). Not auto-retried: the driver backs off.
  rateLimited,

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

  /// Short text suitable for a snackbar. For the kinds the backend writes
  /// driver-facing messages for (403 / 404 / 409 / 422 / 429), the server
  /// `message` is shown verbatim when present; only network/timeout/server
  /// (the retryable kinds) keep the friendly local copy.
  String get userMessage {
    final m = message.trim();
    switch (kind) {
      case ApiErrorKind.network:
        return 'No internet connection. Please try again.';
      case ApiErrorKind.timeout:
        return 'The server is slow. Please try again.';
      case ApiErrorKind.server:
        return 'Server problem. Please try again in a moment.';
      case ApiErrorKind.unauthorized:
        return 'Your session has expired. Please sign in again.';
      case ApiErrorKind.forbidden:
        return m.isNotEmpty ? m : 'You are not allowed to do that.';
      case ApiErrorKind.notFound:
        return m.isNotEmpty ? m : 'This order no longer exists.';
      case ApiErrorKind.conflict:
        return m.isNotEmpty ? m : 'This order was changed by someone else. Refreshing.';
      case ApiErrorKind.rateLimited:
        return m.isNotEmpty ? m : 'Too many requests. Please wait a moment and try again.';
      case ApiErrorKind.validation:
      case ApiErrorKind.unknown:
        return message;
    }
  }

  /// For a change the offline queue kept: it is not lost, and must not be done twice.
  /// Never use it for anything that is not queued (loading a page, handing in cash).
  String get queuedMessage => switch (kind) {
        ApiErrorKind.network => 'No internet connection. Your change is saved and will be sent later.',
        ApiErrorKind.timeout => 'The server is slow. Your change is saved and will be sent later.',
        ApiErrorKind.server => 'Server problem. Your change is saved and will be sent later.',
        _ => userMessage,
      };

  @override
  String toString() => 'ApiException($kind, $statusCode): $message';
}
