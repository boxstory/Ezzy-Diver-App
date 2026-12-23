import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/api_service.dart';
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

class _CountingLocation extends LocationService {
  _CountingLocation() : super(MockApiService());
  int stops = 0;
  @override
  Future<void> stop() async => stops++;
}

class _RecordingApi extends MockApiService {
  final sent = <LocationPing>[];
  @override
  Future<void> sendLocation(LocationPing ping) async => sent.add(ping);
}

void main() {
  test('a parked driver still reports in, but not more often than needed', () async {
    final api = _RecordingApi();
    final svc = LocationService(api)..debugPositionFetcher = () async => _pos(25.28, 51.52);
    var now = DateTime(2026, 12, 22, 12);
    svc.clock = () => now;
    await svc.debugHandlePosition(_pos(25.28, 51.52));
    expect(api.sent, hasLength(1));
    now = now.add(const Duration(minutes: 3));
    await svc.checkParked();
    expect(api.sent, hasLength(1));
    now = now.add(const Duration(minutes: 1));
    await svc.checkParked();
    expect(api.sent, hasLength(2));
  });

  test('parked with no GPS reading: nothing is sent', () async {
    final api = _RecordingApi();
    final svc = LocationService(api)..debugPositionFetcher = () async => throw Exception('no GPS');
    await svc.checkParked();
    expect(api.sent, isEmpty);
  });

  test('going off duty during the GPS reading sends nothing', () async {
    final api = _RecordingApi();
    final reading = Completer<Position>();
    final svc = LocationService(api)..debugPositionFetcher = () => reading.future;
    final check = svc.checkParked();
    await svc.stop();
    reading.complete(_pos(25.28, 51.52));
    await check;
    expect(api.sent, isEmpty);
  });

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

  test('Android shares behind a permanent notification; iPhone does not run in background', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final android = LocationService.streamSettings as AndroidSettings;
    expect(android.foregroundNotificationConfig, isNotNull);
    expect(android.foregroundNotificationConfig!.setOngoing, isTrue);
    expect(android.distanceFilter, 50);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(LocationService.sharesInBackground, isFalse);
    expect(LocationService.streamSettings, isNot(isA<AndroidSettings>()));
    debugDefaultTargetPlatformOverride = null;
  });

  test('leaving the screen keeps sharing on Android; signing out always stops it', () async {
    final svc = _CountingLocation();
    final duty = DutyProvider(svc);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await duty.pause();
    expect(svc.stops, 0);
    await duty.release();
    expect(svc.stops, 1);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await duty.pause();
    expect(svc.stops, 2);
    debugDefaultTargetPlatformOverride = null;
  });

  test('DutyProvider.locationFix delegates to the service', () async {
    final svc = LocationService(MockApiService());
    svc.debugPositionFetcher = () async => _pos(25.1, 51.2);
    final duty = DutyProvider(svc);
    final fix = await duty.locationFix();
    expect(fix!.lat, 25.1);
  });
}
