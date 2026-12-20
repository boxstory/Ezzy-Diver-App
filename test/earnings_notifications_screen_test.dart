import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/state/earnings_provider.dart';
import 'package:ezzy_delivery/state/notifications_provider.dart';
import 'package:ezzy_delivery/screens/earnings_screen.dart';
import 'package:ezzy_delivery/screens/notifications_screen.dart';

void main() {
  testWidgets('EarningsScreen renders wallet, period tabs and lists', (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => EarningsProvider(MockApiService()),
      child: const MaterialApp(home: EarningsScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(find.text('Total Earnings'), findsOneWidget);
    expect(find.text('Week'), findsOneWidget);
    expect(find.text('Month'), findsOneWidget);
    // Scroll the lazy ListView to reach the lower sections.
    await tester.scrollUntilVisible(find.text('Settlements'), 300);
    expect(find.text('Settlements'), findsOneWidget);
  });

  testWidgets('NotificationsScreen lists items and marks one read on tap', (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => NotificationsProvider(MockApiService()),
      child: const MaterialApp(home: NotificationsScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(find.textContaining('unread'), findsOneWidget);
    expect(find.text('New task assigned'), findsOneWidget);

    // Mark all read clears the unread banner to "All caught up".
    await tester.tap(find.text('Mark all read'));
    await tester.pump();
    expect(find.text('All caught up'), findsOneWidget);
    // Drain the mock's pending timer so the test ends clean.
    await tester.pump(const Duration(milliseconds: 300));
  });
}
