import 'package:intl/intl.dart';

// The lossless money sum lives with the other money coercions; re-exported here
// so screens can import it alongside the display helpers.
export '../models/json_utils.dart' show sumMoney;

/// Display helpers shared across the Phase 2 screens.
///
/// Money arrives from the backend as display strings (`str(Decimal)`), e.g.
/// "210.00" or "320". We keep them lossless and only format for display.

final _money = NumberFormat('#,##0.00');

/// Formats a backend money string as `QAR 1,234.00`. Falls back to the raw
/// string prefixed with the currency when it isn't numeric.
String qar(String raw) {
  final v = double.tryParse(raw.trim());
  return v == null ? 'QAR $raw' : 'QAR ${_money.format(v)}';
}

/// Just the number, two decimals (no currency) — for compact tiles.
String amount2(String raw) {
  final v = double.tryParse(raw.trim());
  return v == null ? raw : _money.format(v);
}

/// Normalises a rating to the 0–5 scale. The live backend stores it ×10
/// (48 → 4.8); the mock already uses a 0–5 value (4.7). Anything over 5 is
/// treated as the ×10 form.
double rating5(double r) => r > 5 ? r / 10.0 : r;

/// `Mar 17, 2026`.
String shortDate(DateTime? d) => d == null ? '' : DateFormat('MMM d, yyyy').format(d.toLocal());

/// `Mar 17 · 3:48 PM`.
String dateTimeShort(DateTime? d) =>
    d == null ? '' : DateFormat('MMM d · h:mm a').format(d.toLocal());

/// Coarse relative time, like the PWA's `timesince` ("3h ago").
String timeAgo(DateTime? d) {
  if (d == null) return '';
  final diff = DateTime.now().difference(d.toLocal());
  if (diff.inSeconds < 60) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return shortDate(d);
}
