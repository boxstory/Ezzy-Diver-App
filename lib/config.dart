// Build-time configuration with dev/prod/mock flavors.
//
//   flutter run                                   -> ENV=dev  -> local backend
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
          defaultValue: 'https://CHANGE-ME.example.com/api/v1/');
    case 'mock':
    default:
      return '';
  }
}

class AppConfig {
  static String get apiBaseUrl => resolveBaseUrl(
        const String.fromEnvironment('ENV', defaultValue: 'dev'),
        const String.fromEnvironment('API_BASE_URL'),
      );

  static bool get useMock => apiBaseUrl.isEmpty;

  static const requestTimeout = Duration(seconds: 20);
  static const uploadTimeout = Duration(seconds: 60);

  /// How often the order list refreshes itself while the app is open (gap 12).
  static const pollInterval = Duration(seconds: 45);

  /// Minimum time between two location pings while on duty (gap B4).
  static const locationInterval = Duration(seconds: 60);
}
