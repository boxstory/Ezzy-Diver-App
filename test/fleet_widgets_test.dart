import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/theme.dart';
import 'package:ezzy_delivery/widgets/fleet/fleet_widgets.dart';

Widget _host(Widget child) =>
    MaterialApp(theme: ezzyTheme, home: Scaffold(body: SingleChildScrollView(child: child)));

void main() {
  testWidgets('fleet primitives render their content', (tester) async {
    await tester.pumpWidget(_host(Column(children: const [
      FleetCard(title: 'Wallet', icon: Icons.wallet, child: Text('body')),
      FleetStatTile(icon: Icons.local_shipping, value: '42', label: 'Deliveries', tone: FleetTone.success),
      FleetBadge('2 unread', tone: FleetTone.danger),
      FleetListItem(icon: Icons.notifications, title: 'A task', subtitle: 'tap me'),
      FleetWalletCard(child: Text('COD In-Hand', style: TextStyle(color: Colors.white))),
      FleetEmpty(icon: Icons.inbox, title: 'No Data', text: 'Nothing yet'),
      SectionHeader('account'),
    ])));
    await tester.pump();

    expect(find.text('Wallet'), findsOneWidget);
    expect(find.text('body'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);
    expect(find.text('Deliveries'), findsOneWidget);
    expect(find.text('2 unread'), findsOneWidget);
    expect(find.text('A task'), findsOneWidget);
    expect(find.text('COD In-Hand'), findsOneWidget);
    expect(find.text('No Data'), findsOneWidget);
    expect(find.text('ACCOUNT'), findsOneWidget); // SectionHeader upcases
  });

  testWidgets('FleetListItem fires onTap', (tester) async {
    var tapped = false;
    await tester.pumpWidget(_host(FleetListItem(
      icon: Icons.settings,
      title: 'Settings',
      onTap: () => tapped = true,
    )));
    await tester.tap(find.text('Settings'));
    expect(tapped, isTrue);
  });
}
