import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/contact.dart';
import 'call_log_source.dart';
import 'phone_match.dart';

/// Outcome of reconciling the call log for one order.
class ContactResult {
  const ContactResult({
    required this.orderId,
    required this.attempts,
    required this.outcome,
    required this.trackingUnavailable,
  });

  final String orderId;
  final List<ContactAttempt> attempts;
  final String outcome;
  final bool trackingUnavailable;
}

/// Records Call-button taps as persisted anchors and, on resume, reconciles
/// the device call log into per-order attempts.
class ContactTracker {
  ContactTracker({
    required this.source,
    bool? isAndroid,
    this.anchorTtl = const Duration(hours: 12),
  }) : isAndroid = isAndroid ?? Platform.isAndroid;

  static const _anchorsKey = 'ezzy_contact_anchors';
  static const _watermarkKey = 'ezzy_contact_watermark';
  static const _untrackedKey = 'ezzy_contact_untracked';

  final CallLogSource source;
  final bool isAndroid;
  final Duration anchorTtl;

  Future<void> recordTap({
    required String orderId,
    required String? phone,
    required bool accessGranted,
    DateTime? now,
  }) async {
    if (!isAndroid || phone == null || phone.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    if (!accessGranted) {
      final untracked = _loadUntracked(prefs)..add(orderId);
      await prefs.setString(_untrackedKey, jsonEncode(untracked.toList()));
      return;
    }
    final anchors = _loadAnchors(prefs)
      ..add(ContactAnchor(
        orderId: orderId,
        number: normalizePhone(phone),
        tappedAt: now ?? DateTime.now(),
      ));
    await _saveAnchors(prefs, anchors);
  }

  Future<List<ContactResult>> reconcile() async {
    if (!isAndroid) return [];
    final prefs = await SharedPreferences.getInstance();
    final cutoff = DateTime.now().subtract(anchorTtl);
    var anchors =
        _loadAnchors(prefs).where((a) => !a.tappedAt.isBefore(cutoff)).toList();
    final untracked = _loadUntracked(prefs);
    final watermark = int.tryParse(prefs.getString(_watermarkKey) ?? '') ?? 0;

    final results = <ContactResult>[
      for (final id in untracked)
        ContactResult(
            orderId: id,
            attempts: const [],
            outcome: 'none',
            trackingUnavailable: true),
    ];
    await prefs.setString(_untrackedKey, jsonEncode(<String>[]));

    if (anchors.isEmpty) {
      await _saveAnchors(prefs, anchors);
      return results;
    }

    if (!await source.ensureAccess()) {
      for (final id in anchors.map((a) => a.orderId).toSet()) {
        results.add(ContactResult(
            orderId: id,
            attempts: const [],
            outcome: 'none',
            trackingUnavailable: true));
      }
      await _saveAnchors(prefs, const []);
      return results;
    }

    final earliest = anchors
        .map((a) => a.tappedAt)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final calls = await source.outgoingSince(earliest);
    final m = matchAttempts(
        calls: calls, anchors: anchors, watermarkMs: watermark);
    m.byOrder.forEach((id, attempts) {
      results.add(ContactResult(
          orderId: id,
          attempts: attempts,
          outcome: outcomeFor(attempts),
          trackingUnavailable: false));
    });
    await prefs.setString(_watermarkKey, m.watermarkMs.toString());
    await _saveAnchors(prefs, anchors);
    return results;
  }

  List<ContactAnchor> _loadAnchors(SharedPreferences prefs) {
    final raw = prefs.getString(_anchorsKey);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => ContactAnchor.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Set<String> _loadUntracked(SharedPreferences prefs) {
    final raw = prefs.getString(_untrackedKey);
    if (raw == null) return {};
    try {
      return (jsonDecode(raw) as List).map((e) => e as String).toSet();
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveAnchors(
          SharedPreferences prefs, List<ContactAnchor> anchors) =>
      prefs.setString(
          _anchorsKey, jsonEncode(anchors.map((a) => a.toJson()).toList()));
}
