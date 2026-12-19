import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'services/api_service.dart';
import 'state/auth_provider.dart';
import 'state/orders_provider.dart';
import 'screens/login_screen.dart';
import 'screens/dashboard_screen.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final api = MockApiService(); // swap for a real implementation later
  runApp(
    MultiProvider(
      providers: [
        Provider<ApiService>.value(value: api),
        ChangeNotifierProvider(create: (_) => AuthProvider(api)..restoreSession()),
        ChangeNotifierProvider(create: (_) => OrdersProvider(api)),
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
          return auth.user == null ? const LoginScreen() : const DashboardScreen();
        },
      ),
    );
  }
}
