import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/services/session_store.dart';
import 'package:ezzy_delivery/state/auth_provider.dart';

/// handleExpiredSession must show the server's own 401 text verbatim when there
/// is one (e.g. a switched-off account), and fall back to the spec's exact
/// expired-session wording otherwise (BACKEND_CHANGES.md §2c / errors table).
void main() {
  AuthProvider signedIn() {
    final auth = AuthProvider(MockApiService(), SessionStore());
    auth.user = const User(id: '1', name: 'A', email: 'a@x.qa', role: 'driver');
    return auth;
  }

  test('a switched-off account message is shown verbatim', () {
    final auth = signedIn();
    auth.handleExpiredSession('Your account can no longer use the app. Contact operations.');
    expect(auth.user, isNull);
    expect(auth.error, 'Your account can no longer use the app. Contact operations.');
  });

  test('with no server message, the default expired-session line is used', () {
    final auth = signedIn();
    auth.handleExpiredSession();
    expect(auth.error, 'Your session has expired. Sign in again.');
  });

  test('an empty server message falls back to the default line', () {
    final auth = signedIn();
    auth.handleExpiredSession('   ');
    expect(auth.error, 'Your session has expired. Sign in again.');
  });
}
