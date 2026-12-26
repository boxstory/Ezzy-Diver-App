/// Shared, null-safe JSON coercions for the Django driver payloads.
library;

String jstr(Object? v, [String fallback = '']) => v?.toString() ?? fallback;

String? jstrOrNull(Object? v) => v?.toString();

/// Money and other decimals arrive as strings (`str(Decimal)`); keep them as
/// display strings so no precision is lost. Null, empty or whitespace → "0", so
/// a blank server amount never renders as a bare " QAR".
String jmoney(Object? v) {
  if (v == null) return '0';
  final s = v.toString().trim();
  return s.isEmpty ? '0' : s;
}

/// A money amount the server may not send: null when missing, blank or not a
/// number. The string itself is kept, never a parsed value.
String? jmoneyOrNull(Object? v) {
  if (v is! String && v is! num) return null;
  final s = v.toString().trim();
  return RegExp(r'^-?\d+(\.\d+)?$').hasMatch(s) ? s : null;
}

/// {key: amount} of money strings; entries that are not amounts are skipped.
Map<String, String> jmoneyMap(Object? v) => {
      for (final e in jmap(v).entries)
        if (jmoneyOrNull(e.value) case final amount?) e.key: amount,
    };

/// Normalises a money value to a plain, lossless display string. A backend
/// Decimal string is kept verbatim (so "250.00" stays "250.00"); an integer
/// becomes "120" not "120.0"; null becomes "0". Never float-parses a string,
/// so no precision is lost.
String money2(Object? v) {
  if (v == null) return '0';
  if (v is num) {
    if (v is int) return v.toString();
    return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
  }
  return v.toString().trim();
}

/// Sums money strings in integer minor units (2 decimal places) so there is
/// no floating-point drift, and returns a 2-decimal string. Non-numeric or
/// empty parts count as zero. `sumMoney(['200.50', '120.00'])` -> '320.50'.
String sumMoney(Iterable<String> amounts) {
  var minor = 0;
  for (final a in amounts) {
    final s = a.trim();
    if (s.isEmpty) continue;
    final neg = s.startsWith('-');
    final body = neg ? s.substring(1) : s;
    final dot = body.indexOf('.');
    final whole = dot < 0 ? body : body.substring(0, dot);
    final frac = dot < 0 ? '' : body.substring(dot + 1);
    final w = int.tryParse(whole) ?? 0;
    final f2 = '${frac}00'.substring(0, 2);
    final f = int.tryParse(f2) ?? 0;
    final part = w * 100 + f;
    minor += neg ? -part : part;
  }
  final sign = minor < 0 ? '-' : '';
  final abs = minor.abs();
  return '$sign${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

/// [a] less [b], as exact as [sumMoney]. `subtractMoney('300.00', '350.50')` -> '-50.50'.
String subtractMoney(String a, String b) {
  final s = b.trim();
  return sumMoney([a, s.startsWith('-') ? s.substring(1) : '-$s']);
}

/// True for an amount of at least one dirham (0.01).
bool aboveZero(String amount) {
  final sum = sumMoney([amount]);
  return sum != '0.00' && !sum.startsWith('-');
}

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
