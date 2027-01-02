import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../config.dart';
import 'api_exception.dart';

/// What the website's Google login gives back. The server accepts [code] only
/// together with [verifier], which never leaves this app until then.
class GoogleGrant {
  const GoogleGrant(this.code, this.verifier);
  final String code;
  final String verifier;
}

/// Opens the website's Google login in the phone's browser and waits for it to
/// come back to the app.
class GoogleAuth {
  static const scheme = 'com.ezzydelivery.driver';

  /// Null when the driver closes the browser or cancels.
  Future<GoogleGrant?> authorize() async {
    final random = Random.secure();
    final verifier = _base64(List.generate(32, (_) => random.nextInt(256)));
    final challenge = _base64(sha256.convert(ascii.encode(verifier)).bytes);
    final String result;
    try {
      result = await openBrowser(Uri.parse(AppConfig.apiBaseUrl)
          .resolve('/app-login/google/')
          .replace(queryParameters: {'challenge': challenge}));
    } on PlatformException catch (e) {
      if (e.code == 'CANCELED') return null;
      rethrow;
    }
    final back = Uri.parse(result).queryParameters;
    final code = back['code'];
    if (code != null) return GoogleGrant(code, verifier);
    switch (back['error']) {
      case 'cancelled':
        return null;
      case 'not_linked':
        throw const ApiException(ApiErrorKind.forbidden,
            'This Google account is not linked to a driver. Sign in with your password.');
      default:
        throw const ApiException(
            ApiErrorKind.forbidden, 'Google sign-in did not work. Try again or use your password.');
    }
  }

  /// Returns the address the browser came back with. Tests replace it.
  Future<String> openBrowser(Uri url) =>
      FlutterWebAuth2.authenticate(url: url.toString(), callbackUrlScheme: scheme);

  static String _base64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');
}
