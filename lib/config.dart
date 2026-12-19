/// Build-time configuration (gap 13).
///
///   flutter run                                              -> mock data
///   flutter run --dart-define=API_BASE_URL=https://api.example.com
///
/// No secrets belong here: anything compiled into the app can be extracted.
class AppConfig {
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL');
  static bool get useMock => apiBaseUrl.isEmpty;

  static const requestTimeout = Duration(seconds: 20);
  static const uploadTimeout = Duration(seconds: 60);

  /// How often the order list refreshes itself while the app is open (gap 12).
  static const pollInterval = Duration(seconds: 45);

  /// Minimum time between two location pings while on duty (gap B4).
  static const locationInterval = Duration(seconds: 60);
}
