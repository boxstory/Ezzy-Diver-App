import 'dart:io' show Platform;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Encrypted-at-rest key/value store for the two caches that carry customer
/// data — the order list ([_cacheKey] in OrdersProvider) and the offline queue
/// (delivery codes, "received by" names, amounts). Those used to sit in plain
/// SharedPreferences, readable on a rooted phone or via a device backup.
///
/// On a real device the values live in the OS-encrypted store (Android
/// EncryptedSharedPreferences / iOS Keychain). The first read of a key also
/// imports any plaintext an older build left in SharedPreferences and then
/// deletes it, so nothing stays unencrypted and queued work is never lost on
/// upgrade. If the keystore is momentarily unavailable, writes are dropped
/// rather than written in plaintext — the cache is a convenience, not worth
/// leaking customer data for.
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

  Future<String?> read(String key) async {
    if (_inTest) return (await SharedPreferences.getInstance()).getString(key);
    String? value;
    try {
      value = await _storage.read(key: key);
    } catch (_) {
      return null; // Keystore locked/unreadable: treat as "no cache".
    }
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

  Future<void> write(String key, String value) async {
    if (_inTest) {
      await (await SharedPreferences.getInstance()).setString(key, value);
      return;
    }
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {
      // Keystore unavailable: do not fall back to plaintext.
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
