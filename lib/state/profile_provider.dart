import 'package:flutter/foundation.dart';
import '../models/driver_profile.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';

/// Backs the Profile tab: identity + availability.
class ProfileProvider extends ChangeNotifier {
  ProfileProvider(this._api);
  final ApiService _api;

  /// False when the server has no vehicle/photo editing; hide those actions.
  bool get canEditProfile => _api.canEditProfile;

  DriverProfile? profile;
  bool isLoading = false;
  bool savingAvailability = false;
  bool savingAvatar = false;
  String? error;

  /// Forgets the signed-out driver. Does not notify: called before the next screen is built.
  void reset() {
    profile = null;
    error = null;
  }

  Future<void>? _loading;

  /// Several pages ask for the profile at start-up; they share one request.
  Future<void> load() => _loading ??= _load().whenComplete(() => _loading = null);

  Future<void> _load() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      profile = await _api.getProfile();
    } on ApiException catch (e) {
      error = e.userMessage;
    } catch (_) {
      error = 'Could not load your profile.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Going on duty ends "Offline", and going off duty ends "Available". The other
  /// states (delivering, on break, returning) are the driver's or server's own.
  Future<void> followDuty(bool onDuty) async {
    if (profile == null) await load();
    final now = profile?.availability;
    if (onDuty && now == 'offline') await setAvailability('available');
    if (!onDuty && now == 'available') await setAvailability('offline');
  }

  Future<void> setAvailability(String availability) async {
    savingAvailability = true;
    error = null;
    notifyListeners();
    try {
      profile = await _api.setAvailability(availability);
    } on ApiException catch (e) {
      error = e.userMessage;
    } catch (_) {
      error = 'Could not update availability.';
    } finally {
      savingAvailability = false;
      notifyListeners();
    }
  }

  /// Uploads a new avatar from [photoPath] and refreshes the profile.
  /// Returns true on success.
  Future<bool> uploadAvatar(String photoPath) async {
    savingAvatar = true;
    error = null;
    notifyListeners();
    try {
      await _api.uploadAvatar(photoPath);
      profile = await _api.getProfile();
      return true;
    } on ApiException catch (e) {
      error = e.userMessage;
      return false;
    } catch (_) {
      error = 'Could not update your photo.';
      return false;
    } finally {
      savingAvatar = false;
      notifyListeners();
    }
  }
}
