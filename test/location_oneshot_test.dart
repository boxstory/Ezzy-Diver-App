import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/location_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/state/duty_provider.dart';

Position _pos(double lat, double lng) => Position(
      latitude: lat,
      longitude: lng,
      timestamp: DateTime.now(),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

void main() {
  test('currentFix returns a GeoPoint when a position is available', () async {
    final svc = LocationService(MockApiService());
    svc.debugPositionFetcher = () async => _pos(25.28, 51.52);
    final GeoPoint? fix = await svc.currentFix();
    expect(fix, isNotNull);
    expect(fix!.lat, 25.28);
    expect(fix.lng, 51.52);
  });

  test('currentFix returns null (never throws) when the fetch errors', () async {
    final svc = LocationService(MockApiService());
    svc.debugPositionFetcher = () async => throw Exception('denied');
    expect(await svc.currentFix(), isNull);
  });

  test('currentFix returns null on timeout', () async {
    final svc = LocationService(MockApiService());
    svc.debugPositionFetcher = () => Future.delayed(const Duration(seconds: 2), () => _pos(1, 1));
    expect(await svc.currentFix(timeout: const Duration(milliseconds: 50)), isNull);
  });

  test('DutyProvider.locationFix delegates to the service', () async {
    final svc = LocationService(MockApiService());
    svc.debugPositionFetcher = () async => _pos(25.1, 51.2);
    final duty = DutyProvider(svc);
    final fix = await duty.locationFix();
    expect(fix!.lat, 25.1);
  });
}
