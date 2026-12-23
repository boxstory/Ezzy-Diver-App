import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/contact.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';

void main() {
  test('Mock logContactAttempts sets contact summary', () async {
    final api = MockApiService();
    final o = (await api.getOrders()).orders.first;
    final latest = DateTime.utc(2026, 12, 22, 11);
    final updated = await api.logContactAttempts(
        o.id,
        [
          ContactAttempt(startedAt: latest, durationSec: 5),
          ContactAttempt(startedAt: DateTime.utc(2026, 12, 22, 9), durationSec: 40),
        ],
        outcome: 'contacted',
        trackingUnavailable: true);
    expect(updated.contact!.attempts, 2);
    expect(updated.contact!.outcome, 'contacted');
    expect(updated.contact!.lastCallAt, latest);
    expect(updated.contact!.longestDurationSec, 40);
    expect(updated.contact!.trackingUnavailable, isTrue);
  });
}
