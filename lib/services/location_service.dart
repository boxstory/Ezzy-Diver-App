import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../config.dart';
import '../models/order.dart';
import 'api_exception.dart';
import 'api_service.dart';

enum LocationState { off, on, permissionDenied, servicesDisabled }

/// Shares the driver's position while on duty (gap B4).
/// Foreground only: sharing stops when the app is closed. That keeps app-store
/// review simple; background tracking can be added later if the business needs it.
class LocationService {
  LocationService(this._api);
  final ApiService _api;

  StreamSubscription<Position>? _sub;
  DateTime? _lastSent;
  Position? last;

  Future<LocationState> start() async {
    if (_sub != null) return LocationState.on;
    if (!await Geolocator.isLocationServiceEnabled()) return LocationState.servicesDisabled;

    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      return LocationState.permissionDenied;
    }

    _sub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 50),
    ).listen(_onPosition, onError: (_) {});
    return LocationState.on;
  }

  /// Test seam: feed a position as if it came from the GPS stream.
  @visibleForTesting
  Future<void> debugHandlePosition(Position p) => _onPosition(p);

  Future<void> _onPosition(Position p) async {
    last = p;
    final now = DateTime.now();
    // At most one ping per interval (AppConfig.locationInterval = 60s).
    if (_lastSent != null && now.difference(_lastSent!) < AppConfig.locationInterval) return;
    _lastSent = now;
    try {
      await _api.sendLocation(LocationPing(p.latitude, p.longitude, p.accuracy, p.timestamp));
    } on ApiException catch (e) {
      // A 429 from /driver/location is a back-off signal: keep _lastSent (set
      // above) so the interval guard silently holds us off until the next
      // window, instead of retrying on the very next position.
      if (e.kind != ApiErrorKind.rateLimited) _lastSent = null;
    } catch (_) {
      // A missed ping is fine; clear the stamp so the next position retries.
      _lastSent = null;
    }
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _lastSent = null;
  }

  /// Test seam: overrides how a one-shot position is read.
  @visibleForTesting
  Future<Position> Function()? debugPositionFetcher;

  /// A best-effort one-shot GPS fix for proof/fail. Never throws: returns null
  /// on a denied permission, disabled service, or timeout, so the caller can
  /// simply omit the coordinates.
  Future<GeoPoint?> currentFix({Duration timeout = const Duration(seconds: 8)}) async {
    try {
      final fetch = debugPositionFetcher ??
          () => Geolocator.getCurrentPosition(
                locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
              );
      final p = await fetch().timeout(timeout);
      return GeoPoint(p.latitude, p.longitude);
    } catch (_) {
      return null;
    }
  }

  static Future<void> openSettings() => Geolocator.openAppSettings();
}
