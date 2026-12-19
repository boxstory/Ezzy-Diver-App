import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/order.dart';

/// Keeps the login tokens in the phone's secure storage (Keychain / Keystore),
/// not in plain shared preferences (gap 3).
class SessionStore {
  SessionStore([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'ezzy_session';
  final FlutterSecureStorage _storage;
  AuthSession? _cache;

  Future<AuthSession?> load() async {
    if (_cache != null) return _cache;
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    try {
      return _cache = AuthSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      await clear();
      return null;
    }
  }

  Future<void> save(AuthSession s) async {
    _cache = s;
    await _storage.write(key: _key, value: jsonEncode(s.toJson()));
  }

  /// Removes only this app's session, nothing else (gap 4).
  Future<void> clear() async {
    _cache = null;
    await _storage.delete(key: _key);
  }
}
