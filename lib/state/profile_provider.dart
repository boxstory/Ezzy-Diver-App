import 'package:flutter/foundation.dart';
import '../models/driver_profile.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';

/// Backs the Profile tab: identity + availability.
class ProfileProvider extends ChangeNotifier {
  ProfileProvider(this._api);
  final ApiService _api;

  DriverProfile? profile;
  bool isLoading = false;
  bool savingAvailability = false;
  String? error;

  Future<void> load() async {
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
}
