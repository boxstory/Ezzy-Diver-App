/// One outgoing call-log entry as read from the device.
class RawCall {
  const RawCall({
    required this.number,
    required this.date,
    required this.durationSec,
  });

  final String number;
  final DateTime date;
  final int durationSec;

  Map<String, dynamic> toJson() => {
        'number': number,
        'date': date.toUtc().toIso8601String(),
        'durationSec': durationSec,
      };

  factory RawCall.fromJson(Map<String, dynamic> j) => RawCall(
        number: j['number'] as String,
        date: DateTime.parse(j['date'] as String).toUtc(),
        durationSec: (j['durationSec'] as num).toInt(),
      );
}

/// Source of outgoing call-log entries. The Android implementation lives
/// elsewhere; this is the interface only.
abstract class CallLogSource {
  /// Ensures read access to the call log; returns whether it is granted.
  Future<bool> ensureAccess();

  /// Outgoing calls placed at or after [from].
  Future<List<RawCall>> outgoingSince(DateTime from);
}
