import 'package:flutter/foundation.dart';
import '../models/order.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';
import '../services/session_store.dart';

class AuthProvider extends ChangeNotifier {
  AuthProvider(this._api, this._session);
  final ApiService _api;
  final SessionStore _session;

  User? user;
  bool isLoading = false;
  bool isRestoring = true;
  String? error;

  /// Signs the driver back in from the saved tokens (gap 3).
  /// An expired access token is fine: the API layer refreshes it on first use,
  /// and signs the driver out if that fails.
  Future<void> restoreSession() async {
    try {
      final s = await _session.load();
      if (s != null && !(s.isExpired && s.refreshToken == null)) {
        user = s.user;
      } else if (s != null) {
        await _session.clear();
      }
    } catch (_) {
      // Never let a session-restore failure hang the app on the splash screen.
    } finally {
      isRestoring = false;
      notifyListeners();
    }
  }

  Future<void> login(String email, String password) async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final s = await _api.login(email, password);
      await _session.save(s);
      await _session.saveLastEmail(email.trim());
      user = s.user;
    } on ApiException catch (e) {
      error = e.kind == ApiErrorKind.unauthorized ? 'Invalid email or password' : e.userMessage;
    } catch (_) {
      error = 'Something went wrong. Please try again.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    await _api.logout();
    await _session.clear();
    user = null;
    notifyListeners();
  }

  /// The email/username of the last successful sign-in, for prefilling the login form.
  Future<String?> loadLastEmail() => _session.lastEmail();

  /// Called by the API layer when the server rejects the session. [message] is
  /// the server's own 401 text when there is one — e.g. a switched-off account's
  /// "Your account can no longer use the app. Contact operations." — shown to the
  /// driver verbatim; otherwise the default expired-session line.
  void handleExpiredSession([String? message]) {
    if (user == null) return;
    user = null;
    error = (message != null && message.trim().isNotEmpty)
        ? message.trim()
        : 'Your session has expired. Sign in again.';
    notifyListeners();
  }
}
