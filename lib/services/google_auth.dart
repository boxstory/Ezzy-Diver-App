import 'package:google_sign_in/google_sign_in.dart';

import '../config.dart';

/// Asks the driver to pick a Google account and returns its ID token, which the
/// server checks before signing the driver in.
class GoogleAuth {
  static Future<void>? _ready;

  /// Null when the driver closes the account picker.
  Future<String?> idToken() async {
    final google = GoogleSignIn.instance;
    await (_ready ??= google.initialize(serverClientId: AppConfig.googleClientId));
    try {
      final account = await google.authenticate();
      final token = account.authentication.idToken;
      // Phones are shared: forget the account, so the next driver is asked again.
      await google.signOut();
      if (token == null) throw Exception('Google returned no ID token');
      return token;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }
}
