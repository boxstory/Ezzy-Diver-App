import 'package:call_log/call_log.dart';
import 'package:permission_handler/permission_handler.dart';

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

/// Android implementation backed by the `call_log` plugin. READ_CALL_LOG is
/// obtained through `permission_handler` (Permission.phone group; only the
/// permissions declared in the manifest are actually requested).
///
/// Safe to construct on any platform: no platform channel is touched until a
/// method is called.
class AndroidCallLogSource implements CallLogSource {
  /// Whether READ_CALL_LOG is currently granted (never prompts).
  static Future<bool> hasAccess() async =>
      (await Permission.phone.status).isGranted;

  @override
  Future<bool> ensureAccess() async {
    if (await hasAccess()) return true;
    return (await Permission.phone.request()).isGranted;
  }

  @override
  Future<List<RawCall>> outgoingSince(DateTime from) async {
    final entries = await CallLog.query(
      // call_log's dateFrom is a strict `>`; subtract 1ms so [from] is included.
      dateFrom: from.millisecondsSinceEpoch - 1,
      type: CallType.outgoing,
    );
    final out = <RawCall>[];
    for (final e in entries) {
      final number = e.number;
      final ts = e.timestamp;
      if (number == null || number.isEmpty || ts == null) continue;
      out.add(RawCall(
        number: number,
        date: DateTime.fromMillisecondsSinceEpoch(ts, isUtc: true),
        durationSec: e.duration ?? 0,
      ));
    }
    return out;
  }
}
