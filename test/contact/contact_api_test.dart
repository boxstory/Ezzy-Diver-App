import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/contact.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';

class _CapturingApi extends MockApiService {
  String? lastOutcome;
  List<ContactAttempt> lastAttempts = const [];

  @override
  Future<Order> logContactAttempts(String orderId, List<ContactAttempt> attempts,
      {required String outcome, required bool trackingUnavailable}) async {
    lastOutcome = outcome;
    lastAttempts = attempts;
    return super.logContactAttempts(orderId, attempts,
        outcome: outcome, trackingUnavailable: trackingUnavailable);
  }
}

void main() {
  test('Mock logContactAttempts sets contact summary and status', () async {
    final api = MockApiService();
    final o = (await api.getOrders()).orders.first;
    final updated = await api.logContactAttempts(
        o.id, [ContactAttempt(startedAt: DateTime.utc(2026, 12, 22, 9), durationSec: 20)],
        outcome: 'contacted', trackingUnavailable: false);
    expect(updated.contact!.attempts, 1);
    expect(updated.contact!.outcome, 'contacted');
  });

  test("offline queue 'contact' action dispatches to api", () async {
    final api = _CapturingApi();
    final orderId = (await api.getOrders()).orders.first.id;
    final a = PendingAction(
        '1',
        orderId,
        'contact',
        {
          'attempts': jsonEncode([
            {'startedAt': '2026-12-22T09:00:00Z', 'durationSec': 0}
          ]),
          'outcome': 'non_reachable',
          'trackingUnavailable': false
        },
        DateTime.now());
    await a.run(api);
    expect(api.lastOutcome, 'non_reachable');
    expect(api.lastAttempts.single.durationSec, 0);
  });
}
