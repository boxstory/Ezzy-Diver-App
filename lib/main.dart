import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'config.dart';
import 'services/api_service.dart';
import 'services/mock_api_service.dart';
import 'services/ezzy_api_service.dart';
import 'services/session_store.dart';
import 'services/offline_queue.dart';
import 'services/error_reporter.dart';
import 'services/location_service.dart';
import 'services/push_service.dart';
import 'state/duty_provider.dart';
import 'state/auth_provider.dart';
import 'state/orders_provider.dart';
import 'state/home_provider.dart';
import 'state/earnings_provider.dart';
import 'state/notifications_provider.dart';
import 'state/profile_provider.dart';
import 'screens/login_screen.dart';
import 'screens/home_shell.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final session = SessionStore();
  final ApiService api = AppConfig.useMock
      ? MockApiService()
      : EzzyApiService(baseUrl: AppConfig.apiBaseUrl, session: session);
  final auth = AuthProvider(api, session);
  api.onUnauthorized = auth.handleExpiredSession;
  ErrorReporter.install(api);

  runApp(
    MultiProvider(
      providers: [
        Provider<ApiService>.value(value: api),
        ChangeNotifierProvider.value(value: auth..restoreSession()),
        ChangeNotifierProvider(create: (_) => OrdersProvider(api, OfflineQueue())),
        ChangeNotifierProvider(create: (_) => DutyProvider(LocationService(api))),
        ChangeNotifierProvider(create: (_) => HomeProvider(api)),
        ChangeNotifierProvider(create: (_) => EarningsProvider(api)),
        ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
        ChangeNotifierProvider(create: (_) => ProfileProvider(api)),
        Provider(create: (_) => PushService(api)),
      ],
      child: const EzzyApp(),
    ),
  );
}

class EzzyApp extends StatelessWidget {
  const EzzyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'EZZY Delivery',
      debugShowCheckedModeBanner: false,
      theme: ezzyTheme,
      home: Consumer<AuthProvider>(
        builder: (context, auth, _) {
          if (auth.isRestoring) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return auth.user == null ? const LoginScreen() : const HomeShell();
        },
      ),
    );
  }
}
