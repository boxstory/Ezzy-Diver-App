import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/order.dart';
import '../services/api_service.dart';

class AuthProvider extends ChangeNotifier {
  AuthProvider(this._api);
  final ApiService _api;

  User? user;
  bool isLoading = false;
  bool isRestoring = true;
  String? error;

  /// Keeps the driver signed in across app restarts (demo: stores email only).
  Future<void> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString('user_email');
    if (email != null) {
      user = User(id: prefs.getString('user_id') ?? '', name: prefs.getString('user_name') ?? '',
          email: email, role: 'driver');
    }
    isRestoring = false;
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      user = await _api.login(email, password);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_id', user!.id);
      await prefs.setString('user_name', user!.name);
      await prefs.setString('user_email', user!.email);
    } catch (e) {
      error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    notifyListeners();
  }
}
