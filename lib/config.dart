// Build-time configuration with dev/prod/mock flavors.
//
//   flutter run                                   -> ENV=dev  -> local backend
//   flutter build apk --release                   -> ENV=prod -> live backend
//   flutter run --dart-define=ENV=prod            -> prod backend
//   flutter run --dart-define=ENV=mock            -> mock data (no backend)
//   flutter run --dart-define=API_BASE_URL=https://api.example.com/api/v1/
//                                                 -> explicit override, any env
//
// No secrets belong here: anything compiled into the app can be extracted.
//
// Dev targets a local Django `runserver`. For a USB device, run
// `adb reverse tcp:8000 tcp:8000` so `localhost` reaches the laptop; for an
// Android emulator, override with `--dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1/`.

/// Resolves the REST base URL from the selected environment.
/// An explicit [override] (from `--dart-define=API_BASE_URL=`) always wins.
/// An empty result means mock mode.
String resolveBaseUrl(String env, String override) {
  if (override.isNotEmpty) return override;
  switch (env) {
    case 'dev':
      return 'http://localhost:8000/api/v1/';
    case 'prod':
      return const String.fromEnvironment('PROD_BASE_URL',
          defaultValue: 'https://ezzydelivery.qa/api/v1/');
    case 'mock':
    default:
      return '';
  }
}

class AppConfig {
  /// Shown to the driver; keep the same as `version` in pubspec.yaml.
  static const version = '1.3.4';

  /// Public GitHub repo that hosts release APKs, used by the in-app updater.
  /// Each release tag (e.g. `v1.3.0`) must attach the built `app-release.apk`.
  static const githubOwner = 'boxstory';
  static const githubRepo = 'Ezzy-Diver-App';

  /// The website's Google client ID (public: it is in the site's pages). The
  /// server accepts only Google tokens made for it.
  static const googleClientId =
      '711152324301-hqphv0k2okg0kpilhckllpc21952hbct.apps.googleusercontent.com';

  /// Shows "Continue with Google" on the sign-in screen. Off until the server
  /// has the Google endpoints and Google Cloud knows this app's signing key:
  /// `flutter build apk --release --dart-define=GOOGLE_LOGIN=true`.
  static const googleLogin = bool.fromEnvironment('GOOGLE_LOGIN');

  static String get apiBaseUrl => resolveBaseUrl(
        // A release build is for drivers: never leave it pointing at a laptop.
        const String.fromEnvironment('ENV',
            defaultValue: bool.fromEnvironment('dart.vm.product') ? 'prod' : 'dev'),
        const String.fromEnvironment('API_BASE_URL'),
      );

  static bool get useMock => apiBaseUrl.isEmpty;

  static const requestTimeout = Duration(seconds: 20);
  static const uploadTimeout = Duration(seconds: 60);

  /// How often the order list refreshes itself while the app is open (gap 12).
  static const pollInterval = Duration(seconds: 45);

  /// How soon the order list is asked for again while there is no connection.
  static const offlineRetryInterval = Duration(seconds: 10);

  /// Minimum time between two location pings while on duty (gap B4).
  static const locationInterval = Duration(seconds: 60);
}
