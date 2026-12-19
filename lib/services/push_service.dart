import 'dart:async';
import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'api_service.dart';

/// Push notifications for new or changed orders (gap B6).
///
/// Needs a Firebase project: add android/app/google-services.json and
/// ios/Runner/GoogleService-Info.plist (see README). Without them this does
/// nothing and the app keeps working, falling back to polling.
class PushService {
  PushService(this._api);
  final ApiService _api;
  bool available = false;
  StreamSubscription<RemoteMessage>? _onMessage;
  StreamSubscription<RemoteMessage>? _onOpened;
  StreamSubscription<String>? _onToken;

  /// [onOrdersChanged] runs when a push says orders changed.
  Future<void> start(void Function() onOrdersChanged) async {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      final m = FirebaseMessaging.instance;
      await m.requestPermission();
      final token = await m.getToken();
      if (token != null) await _api.registerDevice(token, Platform.operatingSystem);
      _onToken = m.onTokenRefresh.listen((t) => _api.registerDevice(t, Platform.operatingSystem).catchError((_) {}));
      _onMessage = FirebaseMessaging.onMessage.listen((_) => onOrdersChanged());
      _onOpened = FirebaseMessaging.onMessageOpenedApp.listen((_) => onOrdersChanged());
      available = true;
    } catch (_) {
      available = false; // Firebase not configured yet: polling still works.
    }
  }

  Future<void> stop() async {
    await _onMessage?.cancel();
    await _onOpened?.cancel();
    await _onToken?.cancel();
    _onMessage = _onOpened = null;
    _onToken = null;
    if (available) {
      try {
        await FirebaseMessaging.instance.deleteToken();
      } catch (_) {}
    }
  }
}
