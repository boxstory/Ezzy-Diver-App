import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/models/order.dart';
import 'package:ezzy_delivery/widgets/zone_grid.dart';
import 'package:ezzy_delivery/widgets/fleet/fleet_widgets.dart';

void main() {
  testWidgets('ZoneGrid shows zone/building and em dash for null street', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: ZoneGrid(Place(zone: '74', building: '43', street: null))),
    ));
    expect(find.text('74'), findsOneWidget);
    expect(find.text('43'), findsOneWidget);
    expect(find.text('—'), findsWidgets);
    expect(find.text('ZONE'), findsOneWidget);
    expect(find.text('ST'), findsOneWidget);
    expect(find.text('BLDG'), findsOneWidget);
    expect(find.text('UNIT'), findsNothing);
  });

  testWidgets('ZoneGrid adds UNIT cell only when unit present', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: ZoneGrid(Place(zone: '74', unit: '5B'))),
    ));
    expect(find.text('UNIT'), findsOneWidget);
    expect(find.text('5B'), findsOneWidget);
  });

  testWidgets('precisionChip by_staff renders "By Staff"', (tester) async {
    final chip = precisionChip('by_staff');
    expect(chip, isNotNull);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: chip!)));
    expect(find.text('By Staff'), findsOneWidget);
  });

  test('precisionChip mapping', () {
    expect(precisionChip('weird'), isNull);
    expect(precisionChip(null), isNull);
    FleetBadge b(String p) => precisionChip(p)! as FleetBadge;
    expect(b('exact').tone, FleetTone.success);
    expect(b('by_driver').text, 'By Driver');
    expect(b('street').tone, FleetTone.info);
    expect(b('landmark').text, 'Landmark');
    expect(b('zone_center').tone, FleetTone.warning);
    expect(b('ai_estimate').text, 'AI Est.');
    expect(b('by_customer').tone, FleetTone.neutral);
  });
}
