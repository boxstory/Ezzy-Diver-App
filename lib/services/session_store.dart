import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/order.dart';

/// Keeps the login tokens in the phone's secure storage (Keychain / Keystore),
/// not in plain shared preferences (gap 3).
class SessionStore {
  /// The wallet/profile API session (DRF token).
  SessionStore([FlutterSecureStorage? storage]) : this._('ezzy_session', storage);

  /// The orders API session (Bearer + refresh token). It has its own key so the
  /// two sessions never overwrite or clear each other.
  SessionStore.orders([FlutterSecureStorage? storage]) : this._('ezzy_orders_session', storage);

  SessionStore._(this._key, FlutterSecureStorage? storage)
      : _storage = storage ?? const FlutterSecureStorage();

  final String _key;
  static const _emailKey = 'ezzy_last_email';
  final FlutterSecureStorage _storage;
  AuthSession? _cache;

  Future<AuthSession?> load() async {
    if (_cache != null) return _cache;
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return null;
      return _cache = AuthSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      // `read` can throw a PlatformException on a corrupted/locked
      // Keystore/Keychain, and the decode can throw on a bad payload. Start
      // signed-out instead of crashing on launch; clear best-effort.
      try {
        await clear();
      } catch (_) {}
      return null;
    }
  }

  Future<void> save(AuthSession s) async {
    _cache = s;
    await _storage.write(key: _key, value: jsonEncode(s.toJson()));
  }

  /// The email/username of the last successful sign-in, used to prefill the login
  /// form. Kept across logouts (clear() does not touch it), so it is never a token.
  Future<String?> lastEmail() => _storage.read(key: _emailKey);

  Future<void> saveLastEmail(String email) =>
      _storage.write(key: _emailKey, value: email);

  /// Removes only this app's session, nothing else (gap 4).
  Future<void> clear() async {
    _cache = null;
    await _storage.delete(key: _key);
  }
}
