import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/state/home_provider.dart';
import 'package:ezzy_delivery/state/notifications_provider.dart';
import 'package:ezzy_delivery/widgets/skeleton.dart';
import 'package:ezzy_delivery/screens/home_screen.dart';
import 'package:ezzy_delivery/theme.dart';

void main() {
  testWidgets('HomeScreen renders wallet, today stats and recent activity', (tester) async {
    final api = MockApiService();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => HomeProvider(api)),
          ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    // Shimmer skeletons while loading (not a bare spinner).
    await tester.pump();
    await tester.pump();
    expect(find.byType(EzzySkeleton), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    // Resolve the mock delays (two chained GETs + transactions). pumpAndSettle
    // cannot be used while the skeleton shimmer repeats, so drain with timed pumps.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(find.text('COD In-Hand'), findsOneWidget);
    expect(find.text('Wallet Available'), findsOneWidget);
    expect(find.text("Today's Deliveries"), findsOneWidget);
    expect(find.text('This Week'), findsOneWidget);
    expect(find.text('Recent Activity'), findsOneWidget);
    // mock seeds at least one transaction
    expect(find.textContaining('QAR'), findsWidgets);
    // Premium: the greeting carries no platform emoji.
    expect(find.textContaining('👋'), findsNothing);
  });

  testWidgets('This Week rating uses a gold star icon, not the star emoji', (tester) async {
    final api = MockApiService();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => HomeProvider(api)),
          ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    // No ⭐ emoji anywhere — the rating renders a gold Material star instead.
    expect(find.textContaining('⭐'), findsNothing);
    final goldStar = find.byWidgetPredicate(
        (w) => w is Icon && w.icon == Icons.star && w.color == EzzyColors.gold);
    expect(goldStar, findsOneWidget);
  });
}
