import '../../models/contact.dart';
import 'call_log_source.dart';

/// A recorded "driver tapped call" moment for an order. [number] is already
/// normalized (see [normalizePhone]).
class ContactAnchor {
  const ContactAnchor({
    required this.orderId,
    required this.number,
    required this.tappedAt,
  });

  final String orderId;
  final String number;
  final DateTime tappedAt;

  Map<String, dynamic> toJson() => {
        'orderId': orderId,
        'number': number,
        'tappedAt': tappedAt.toUtc().toIso8601String(),
      };

  factory ContactAnchor.fromJson(Map<String, dynamic> j) => ContactAnchor(
        orderId: j['orderId'] as String,
        number: j['number'] as String,
        tappedAt: DateTime.parse(j['tappedAt'] as String).toUtc(),
      );
}

/// Digits only, drop a leading Qatar `974`, keep the last 8 digits.
/// Returns fewer than 8 digits for short/withheld numbers.
String normalizePhone(String raw) {
  var d = raw.replaceAll(RegExp(r'\D'), '');
  if (d.length > 8 && d.startsWith('974')) d = d.substring(3);
  return d.length > 8 ? d.substring(d.length - 8) : d;
}

/// True only when both numbers normalize to the same 8-digit value.
bool phonesMatch(String a, String b) {
  final na = normalizePhone(a);
  final nb = normalizePhone(b);
  return na.length == 8 && nb.length == 8 && na == nb;
}

/// Matches device call-log entries to tap anchors. A call counts iff its
/// number matches an anchor, it is at/after that anchor's tap, and it is newer
/// than [watermarkMs]. Each call goes to the matching anchor with the greatest
/// `tappedAt <= call.date`.
({Map<String, List<ContactAttempt>> byOrder, int watermarkMs}) matchAttempts({
  required List<RawCall> calls,
  required List<ContactAnchor> anchors,
  required int watermarkMs,
}) {
  final byOrder = <String, List<ContactAttempt>>{};
  var newMark = watermarkMs;
  for (final call in calls) {
    final ms = call.date.millisecondsSinceEpoch;
    if (ms <= watermarkMs) continue;
    ContactAnchor? best;
    for (final a in anchors) {
      if (!phonesMatch(call.number, a.number)) continue;
      if (ms < a.tappedAt.millisecondsSinceEpoch) continue;
      if (best == null ||
          a.tappedAt.millisecondsSinceEpoch >
              best.tappedAt.millisecondsSinceEpoch) {
        best = a;
      }
    }
    if (best == null) continue;
    byOrder
        .putIfAbsent(best.orderId, () => [])
        .add(ContactAttempt(startedAt: call.date, durationSec: call.durationSec));
    if (ms > newMark) newMark = ms;
  }
  return (byOrder: byOrder, watermarkMs: newMark);
}

/// `'contacted'` if any attempt connected, else `'non_reachable'`.
String outcomeFor(List<ContactAttempt> attempts) =>
    attempts.any((a) => a.connected) ? 'contacted' : 'non_reachable';
