/// Shared, null-safe JSON coercions for the Django driver payloads.
library;

String jstr(Object? v, [String fallback = '']) => v?.toString() ?? fallback;

String? jstrOrNull(Object? v) => v?.toString();

/// Money and other decimals arrive as strings (`str(Decimal)`); keep them as
/// display strings so no precision is lost. Falls back to "0".
String jmoney(Object? v) => v == null ? '0' : v.toString();

int jint(Object? v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? double.tryParse(v)?.toInt() ?? fallback;
  return fallback;
}

int? jintOrNull(Object? v) => v == null ? null : jint(v);

double jdouble(Object? v, [double fallback = 0.0]) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? fallback;
  return fallback;
}

bool jbool(Object? v, [bool fallback = false]) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) return v == 'true' || v == '1';
  return fallback;
}

DateTime? jdate(Object? v) {
  if (v is String && v.isNotEmpty) return DateTime.tryParse(v);
  return null;
}

Map<String, dynamic> jmap(Object? v) =>
    v is Map ? v.cast<String, dynamic>() : const <String, dynamic>{};

List<dynamic> jlist(Object? v) => v is List ? v : const [];
