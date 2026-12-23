import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/order.dart';
import '../services/location_service.dart';

/// On-duty switch. While on duty, the driver's location is shared (gap B4).
class DutyProvider extends ChangeNotifier {
  DutyProvider(this._location);
  final LocationService _location;
  static const _key = 'ezzy_on_duty';

  bool onDuty = false;
  LocationState state = LocationState.off;

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_key) ?? false) await setOnDuty(true);
  }

  Future<void> setOnDuty(bool value) async {
    if (value) {
      state = await _location.start();
      onDuty = state == LocationState.on;
    } else {
      await _location.stop();
      onDuty = false;
      state = LocationState.off;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, onDuty);
    notifyListeners();
  }

  /// A best-effort one-shot GPS fix, for attaching to a proof/fail. Null when
  /// unavailable; never throws.
  Future<GeoPoint?> locationFix() => _location.currentFix();

  /// Signed out (even by an expired session): nobody is tracked without a session.
  /// The switch position is kept, so signing back in resumes duty.
  Future<void> release() => _location.stop();

  /// The app left the screen. Android keeps sharing behind its notification (the
  /// driver is usually in Google Maps); elsewhere GPS pauses until [resume].
  Future<void> pause() async {
    if (!LocationService.sharesInBackground) await _location.stop();
  }

  Future<void> resume() async {
    if (onDuty) state = await _location.start();
    notifyListeners();
  }
}
