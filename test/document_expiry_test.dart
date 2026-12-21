import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/widgets/fleet/fleet_widgets.dart';
import 'package:ezzy_delivery/screens/vehicles_documents_screen.dart';

void main() {
  test('null expiry → no badge', () {
    expect(documentExpiryBadge(null), isNull);
  });

  test('far-future expiry → no badge', () {
    expect(documentExpiryBadge(DateTime.now().add(const Duration(days: 365))), isNull);
  });

  test('within 30 days → Expiring (warning)', () {
    final b = documentExpiryBadge(DateTime.now().add(const Duration(days: 10)));
    expect(b, isNotNull);
    expect(b!.label, 'Expiring');
    expect(b.tone, FleetTone.warning);
  });

  test('already past → Expired (danger)', () {
    final b = documentExpiryBadge(DateTime.now().subtract(const Duration(days: 2)));
    expect(b, isNotNull);
    expect(b!.label, 'Expired');
    expect(b.tone, FleetTone.danger);
  });
}
