import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/state/home_provider.dart';
import 'package:ezzy_delivery/screens/home_screen.dart';

void main() {
  testWidgets('HomeScreen renders wallet, today stats and recent activity', (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => HomeProvider(MockApiService()),
        child: const MaterialApp(home: Scaffold(body: HomeScreen())),
      ),
    );
    // Spinner while loading.
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    // Resolve the mock delays + rebuild.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(find.text('COD In-Hand'), findsOneWidget);
    expect(find.text('Wallet Available'), findsOneWidget);
    expect(find.text("Today's Deliveries"), findsOneWidget);
    expect(find.text('This Week'), findsOneWidget);
    expect(find.text('Recent Activity'), findsOneWidget);
    // mock seeds at least one transaction
    expect(find.textContaining('QR'), findsWidgets);
  });
}
