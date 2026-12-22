import 'json_utils.dart';

/// One cellular call the driver placed to the customer, with how long it ran.
class ContactAttempt {
  final DateTime startedAt;
  final int durationSec;
  const ContactAttempt({required this.startedAt, required this.durationSec});

  /// True when the call actually connected (ran for any time at all).
  bool get connected => durationSec > 0;

  factory ContactAttempt.fromJson(Map j) => ContactAttempt(
        startedAt: jdate(j['startedAt']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        durationSec: jint(j['durationSec']),
      );

  Map<String, dynamic> toJson() => {
        'startedAt': startedAt.toUtc().toIso8601String(),
        'durationSec': durationSec,
      };
}

/// Server-side roll-up of the driver's call attempts for one order.
class ContactSummary {
  final int attempts;
  final DateTime? lastCallAt;
  final int longestDurationSec;
  final String outcome;
  final bool trackingUnavailable;
  const ContactSummary({
    required this.attempts,
    this.lastCallAt,
    required this.longestDurationSec,
    required this.outcome,
    required this.trackingUnavailable,
  });

  static ContactSummary? fromJson(Object? j) {
    if (j is! Map) return null;
    return ContactSummary(
      attempts: jint(j['attempts']),
      lastCallAt: jdate(j['lastCallAt']),
      longestDurationSec: jint(j['longestDurationSec']),
      outcome: (j['outcome'] as String?) ?? '',
      trackingUnavailable: j['trackingUnavailable'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'attempts': attempts,
        'lastCallAt': lastCallAt?.toUtc().toIso8601String(),
        'longestDurationSec': longestDurationSec,
        'outcome': outcome,
        'trackingUnavailable': trackingUnavailable,
      };
}
