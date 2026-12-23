import 'dart:async';
import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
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

  /// Test seams: supply a token without Firebase, and a message stream to
  /// drive the orders-changed callback. Mirrors LocationService.debugPositionFetcher.
  @visibleForTesting
  Future<String?> Function()? debugTokenFetcher;
  @visibleForTesting
  Stream<RemoteMessage>? debugOnMessage;

  /// [onOrdersChanged] runs when a push says orders changed. Android shows the
  /// "New order assigned" alert itself while the app is closed; with the app open
  /// it does not, so [onNewOrder] must. [onOpened] runs when the alert is tapped.
  Future<void> start(void Function() onOrdersChanged,
      {void Function(String title)? onNewOrder, void Function()? onOpened}) async {
    try {
      final String? token;
      final Stream<RemoteMessage> onMessage;
      if (debugTokenFetcher != null) {
        token = await debugTokenFetcher!();
        onMessage = debugOnMessage ?? const Stream<RemoteMessage>.empty();
      } else {
        if (Firebase.apps.isEmpty) await Firebase.initializeApp();
        final m = FirebaseMessaging.instance;
        await m.requestPermission();
        token = await m.getToken();
        _onToken = m.onTokenRefresh.listen((t) => _api.registerDevice(t, Platform.operatingSystem).catchError((_) {}));
        _onOpened = FirebaseMessaging.onMessageOpenedApp.listen((_) {
          onOrdersChanged();
          onOpened?.call();
        });
        if (await m.getInitialMessage() != null) onOpened?.call();
        onMessage = FirebaseMessaging.onMessage;
      }
      if (token != null) await _api.registerDevice(token, Platform.operatingSystem);
      _onMessage = onMessage.listen((m) {
        onOrdersChanged();
        final title = m.notification?.title;
        if (title != null) onNewOrder?.call(title);
      });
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
