import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/services/api_exception.dart';
import 'package:ezzy_delivery/services/google_auth.dart';

class _Auth extends GoogleAuth {
  _Auth(this.answer);
  final String Function() answer;
  late Uri opened;
  @override
  Future<String> openBrowser(Uri url) async {
    opened = url;
    return answer();
  }
}

void main() {
  const back = 'com.ezzydelivery.driver://google-login';

  test('opens the website with a challenge that matches the secret kept in the app', () async {
    final auth = _Auth(() => '$back?code=abc%3A1');
    final grant = (await auth.authorize())!;
    expect(auth.opened.path, '/app-login/google/');
    expect(grant.code, 'abc:1');
    expect(auth.opened.queryParameters['challenge'],
        base64Url.encode(sha256.convert(ascii.encode(grant.verifier)).bytes).replaceAll('=', ''));
    expect(auth.opened.toString(), isNot(contains(grant.verifier)));
  });

  test('closing the browser or cancelling is not an error', () async {
    expect(await _Auth(() => throw PlatformException(code: 'CANCELED')).authorize(), isNull);
    expect(await _Auth(() => '$back?error=cancelled').authorize(), isNull);
  });

  test('a Google account with no driver says so', () {
    expect(_Auth(() => '$back?error=not_linked').authorize(),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('not linked'))));
    expect(_Auth(() => '$back?error=failed').authorize(), throwsA(isA<ApiException>()));
  });
}
