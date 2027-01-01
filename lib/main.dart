import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'services/api_service.dart';
import 'services/mock_api_service.dart';
import 'services/hybrid_api_service.dart';
import 'services/session_store.dart';
import 'services/offline_queue.dart';
import 'services/error_reporter.dart';
import 'services/location_service.dart';
import 'services/push_service.dart';
import 'services/contact/call_log_source.dart';
import 'services/contact/contact_tracker.dart';
import 'state/duty_provider.dart';
import 'state/auth_provider.dart';
import 'state/orders_provider.dart';
import 'state/home_provider.dart';
import 'state/earnings_provider.dart';
import 'state/notifications_provider.dart';
import 'state/profile_provider.dart';
import 'state/theme_provider.dart';
import 'screens/login_screen.dart';
import 'screens/home_shell.dart';
import 'screens/splash_screen.dart';
import 'theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final themeProvider = ThemeProvider(prefs)..load();
  final session = SessionStore.orders();
  final ApiService api = AppConfig.useMock
      ? MockApiService()
      : HybridApiService(
          baseUrl: AppConfig.apiBaseUrl,
          ordersSession: session,
          walletSession: SessionStore(),
        );
  final auth = AuthProvider(api, session);
  api.onUnauthorized = auth.handleExpiredSession;
  ErrorReporter.install(api);

  runApp(
    MultiProvider(
      providers: [
        Provider<ApiService>.value(value: api),
        ChangeNotifierProvider.value(value: themeProvider),
        ChangeNotifierProvider.value(value: auth..restoreSession()),
        ChangeNotifierProvider(create: (_) => OrdersProvider(api, OfflineQueue())),
        ChangeNotifierProvider(create: (_) => DutyProvider(LocationService(api))),
        ChangeNotifierProvider(create: (_) => HomeProvider(api)),
        ChangeNotifierProvider(create: (_) => EarningsProvider(api)),
        ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
        ChangeNotifierProvider(create: (_) => ProfileProvider(api)),
        Provider(create: (_) => PushService(api)),
        Provider<ContactTracker>(create: (_) => ContactTracker(source: AndroidCallLogSource())),
      ],
      child: const EzzyApp(),
    ),
  );
}

class EzzyApp extends StatelessWidget {
  const EzzyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeMode = context.watch<ThemeProvider>().mode;
    return MaterialApp(
      title: 'EZZYGO Delivery',
      debugShowCheckedModeBanner: false,
      theme: ezzyTheme,
      darkTheme: ezzyDarkTheme,
      themeMode: themeMode,
      home: Consumer<AuthProvider>(
        builder: (context, auth, _) {
          if (auth.isRestoring) {
            return const EzzySplash();
          }
          return auth.user == null ? const LoginScreen() : const HomeShell();
        },
      ),
    );
  }
}
