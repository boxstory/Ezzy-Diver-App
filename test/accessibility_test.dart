import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/state/notifications_provider.dart';
import 'package:ezzy_delivery/theme.dart';
import 'package:ezzy_delivery/widgets/fleet/fleet_widgets.dart';
import 'package:ezzy_delivery/widgets/notification_bell.dart';

void main() {
  testWidgets('FleetStatTile merges its value and label into one semantics node',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: FleetStatTile(icon: Icons.inventory_2, value: '5', label: 'Total'),
      ),
    ));

    // One merged node carrying both, not two fragments.
    expect(find.bySemanticsLabel(RegExp(r'5\s+Total')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('notification bell exposes a Notifications button label',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => NotificationsProvider(MockApiService()),
        child: MaterialApp(
          theme: ezzyTheme,
          home: const Scaffold(appBar: null, body: NotificationBell()),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Notifications'), findsOneWidget);
    handle.dispose();
  });
}
