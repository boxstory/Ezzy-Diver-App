import 'dart:io' show Platform;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The phone's secure store did not answer. Not the same as "nothing stored":
/// whoever asked must not treat it as empty and write over what is there.
class SecureCacheLocked implements Exception {
  const SecureCacheLocked();
}

/// Encrypted-at-rest key/value store for the two caches that carry customer
/// data — the order list ([_cacheKey] in OrdersProvider) and the offline queue
/// (delivery codes, "received by" names, amounts). Those used to sit in plain
/// SharedPreferences, readable on a rooted phone or via a device backup.
///
/// On a real device the values live in the OS-encrypted store (Android
/// EncryptedSharedPreferences / iOS Keychain). The first read of a key also
/// imports any plaintext an older build left in SharedPreferences and then
/// deletes it, so nothing stays unencrypted and queued work is never lost on
/// upgrade. If the keystore stays unavailable after a few tries, [read] throws
/// [SecureCacheLocked] and [write] returns false; nothing is written in plaintext.
///
/// Unit tests run with no secure-storage plugin registered. `flutter test`
/// sets the `FLUTTER_TEST` environment variable; there we use plain
/// SharedPreferences so tests need no native channel stub. This branch never
/// runs on a device.
class SecureCache {
  SecureCache([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static final bool _inTest = Platform.environment.containsKey('FLUTTER_TEST');

  /// A locked keystore usually opens again within moments.
  static Future<T> _patiently<T>(Future<T> Function() work) async {
    for (var i = 1;; i++) {
      try {
        return await work();
      } catch (_) {
        if (i == 4) throw const SecureCacheLocked();
        await Future<void>.delayed(Duration(milliseconds: 150 * i));
      }
    }
  }

  Future<String?> read(String key) async {
    if (_inTest) return (await SharedPreferences.getInstance()).getString(key);
    final value = await _patiently(() => _storage.read(key: key));
    if (value != null) return value;
    // Secure store empty — migrate any legacy plaintext, then scrub it.
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(key);
    if (legacy == null) return null;
    try {
      await _storage.write(key: key, value: legacy);
      await prefs.remove(key);
    } catch (_) {
      // Migration is best-effort; still return the value so nothing is lost.
    }
    return legacy;
  }

  /// False when it could not be stored: never written in plaintext instead.
  Future<bool> write(String key, String value) async {
    if (_inTest) return (await SharedPreferences.getInstance()).setString(key, value);
    try {
      await _patiently(() => _storage.write(key: key, value: value));
      return true;
    } on SecureCacheLocked {
      return false;
    }
  }

  Future<void> remove(String key) async {
    if (_inTest) {
      await (await SharedPreferences.getInstance()).remove(key);
      return;
    }
    try {
      await _storage.delete(key: key);
    } catch (_) {}
    // Also drop any legacy plaintext copy left before migration.
    try {
      await (await SharedPreferences.getInstance()).remove(key);
    } catch (_) {}
  }
}
