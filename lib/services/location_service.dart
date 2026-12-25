import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../config.dart';
import '../models/order.dart';
import 'api_exception.dart';
import 'api_service.dart';

enum LocationState { off, on, permissionDenied, servicesDisabled }

/// Shares the driver's position while on duty (gap B4).
/// On Android it keeps going while the driver is in Google Maps or Waze: a
/// foreground service runs behind a permanent notification, so tracking is never
/// hidden. It stops when the driver goes off duty or closes the app. On iPhone
/// it still pauses in the background.
class LocationService {
  LocationService(this._api);
  final ApiService _api;

  /// Whether sharing may continue while another app is on screen.
  static bool get sharesInBackground => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @visibleForTesting
  static LocationSettings get streamSettings => sharesInBackground
      ? AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 50,
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'EZZYGO Delivery: on duty',
            notificationText: 'Sharing your location with the office. Go off duty to stop.',
            notificationChannelName: 'On-duty location',
            notificationIcon: AndroidResource(name: 'ic_stat_ezzy', defType: 'drawable'),
            setOngoing: true,
          ),
        )
      : const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 50);

  StreamSubscription<Position>? _sub;
  DateTime? _lastSent;
  Position? last;

  /// A parked driver does not move 50 m, so the GPS stream stays silent and the
  /// office map calls him stale after 10 minutes. After this long without a sent
  /// position, a fresh one is read and sent.
  static const parkedInterval = Duration(minutes: 4);
  Timer? _parkedTimer;
  bool _checkingParked = false;
  int _session = 0;

  @visibleForTesting
  DateTime Function() clock = DateTime.now;

  Future<LocationState> start() async {
    if (_sub != null) return LocationState.on;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return LocationState.servicesDisabled;

      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        return LocationState.permissionDenied;
      }

      _sub = Geolocator.getPositionStream(
        locationSettings: streamSettings,
      ).listen(_onPosition, onError: (_) {});
      _parkedTimer?.cancel();
      _parkedTimer = Timer.periodic(const Duration(minutes: 1), (_) => checkParked());
      return LocationState.on;
    } catch (_) {
      // Geolocator can throw (e.g. PermissionRequestInProgressException when a
      // request is already pending, or a platform error). Never let it crash the
      // duty toggle (tasks_screen switch) or the fire-and-forget resume/restore
      // in home_shell: report off so the driver can simply try again.
      return LocationState.off;
    }
  }

  /// Test seam: feed a position as if it came from the GPS stream.
  @visibleForTesting
  Future<void> debugHandlePosition(Position p) => _onPosition(p);

  /// Sends a fresh position when none has gone out for [parkedInterval]. Without a
  /// new GPS reading nothing is sent: an old position is never passed off as new.
  @visibleForTesting
  Future<void> checkParked() async {
    final sent = _lastSent;
    if (_checkingParked || (sent != null && clock().difference(sent) < parkedInterval)) return;
    _checkingParked = true;
    final session = _session;
    try {
      final p = await _readPosition().timeout(const Duration(seconds: 20));
      // He may have gone off duty while the GPS was working.
      if (session == _session) await _onPosition(p);
    } catch (_) {
      // No GPS right now; the next check tries again.
    } finally {
      _checkingParked = false;
    }
  }

  Future<void> _onPosition(Position p) async {
    last = p;
    final now = clock();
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
    _session++;
    _parkedTimer?.cancel();
    _parkedTimer = null;
    await _sub?.cancel();
    _sub = null;
    _lastSent = null;
  }

  /// Test seam: overrides how a one-shot position is read.
  @visibleForTesting
  Future<Position> Function()? debugPositionFetcher;

  Future<Position> _readPosition() => (debugPositionFetcher ??
      () => Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
          ))();

  /// A best-effort one-shot GPS fix for proof/fail. Never throws: returns null
  /// on a denied permission, disabled service, or timeout, so the caller can
  /// simply omit the coordinates.
  Future<GeoPoint?> currentFix({Duration timeout = const Duration(seconds: 8)}) async {
    try {
      final p = await _readPosition().timeout(timeout);
      return GeoPoint(p.latitude, p.longitude);
    } catch (_) {
      return null;
    }
  }

  static Future<void> openSettings() => Geolocator.openAppSettings();
}
