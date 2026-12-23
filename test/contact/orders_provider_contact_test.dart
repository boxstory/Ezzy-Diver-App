import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezzy_delivery/models/contact.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/offline_queue.dart';
import 'package:ezzy_delivery/state/orders_provider.dart';

class _FakeApi extends MockApiService {
  _FakeApi({this.fail = false});
  final bool fail;
  int calls = 0;

  @override
  Future<Order> logContactAttempts(String orderId, List<ContactAttempt> attempts,
      {required String outcome, required bool trackingUnavailable}) async {
    calls++;
    if (fail) throw Exception('network down');
    return super.logContactAttempts(orderId, attempts,
        outcome: outcome, trackingUnavailable: trackingUnavailable);
  }
}

final _attempt = ContactAttempt(startedAt: DateTime.utc(2026, 12, 22, 9), durationSec: 20);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('logContact attaches the summary optimistically and sends best-effort', () async {
    final api = _FakeApi();
    final p = OrdersProvider(api, OfflineQueue());
    await p.fetch();
    final id = p.orders.first.id;
    await p.logContact(id, [_attempt], outcome: 'contacted', trackingUnavailable: false);
    final o = p.orders.firstWhere((o) => o.id == id);
    expect(o.contact, isNotNull);
    expect(o.contact!.attempts, 1);
    expect(api.calls, 1);
  });

  test('logContact swallows a send failure, keeps the summary, keeps the order', () async {
    final api = _FakeApi(fail: true);
    final p = OrdersProvider(api, OfflineQueue());
    await p.fetch();
    final count = p.orders.length;
    final id = p.orders.first.id;
    await p.logContact(id, [_attempt], outcome: 'contacted', trackingUnavailable: false);
    expect(p.orders.length, count);
    final o = p.orders.firstWhere((o) => o.id == id);
    expect(o.contact!.attempts, 1);
    expect(api.calls, 1);
  });
}
