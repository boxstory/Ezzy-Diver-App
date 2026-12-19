import 'dart:async';
import 'package:geolocator/geolocator.dart';
import '../config.dart';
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

  Future<void> _onPosition(Position p) async {
    last = p;
    final now = DateTime.now();
    if (_lastSent != null && now.difference(_lastSent!) < AppConfig.locationInterval) return;
    _lastSent = now;
    try {
      await _api.sendLocation(LocationPing(p.latitude, p.longitude, p.accuracy, p.timestamp));
    } catch (_) {
      // A missed ping is fine; the next one will follow.
      _lastSent = null;
    }
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _lastSent = null;
  }

  static Future<void> openSettings() => Geolocator.openAppSettings();
}
