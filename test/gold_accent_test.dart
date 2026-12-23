import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/theme.dart';
import 'package:ezzy_delivery/widgets/fleet/fleet_widgets.dart';

void main() {
  testWidgets('FleetWalletCard paints a gold hairline accent', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: FleetWalletCard(child: SizedBox(width: 200, height: 80)),
      ),
    ));
    final goldHairline = tester
        .widgetList<Container>(find.byType(Container))
        .any((c) => c.color == EzzyColors.gold);
    expect(goldHairline, isTrue, reason: 'expected a gold hairline Container');
  });

  testWidgets('FleetWalletCard keeps its navy brand gradient', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: FleetWalletCard(child: SizedBox(width: 200, height: 80)),
      ),
    ));
    final hasNavyGradient = tester.widgetList<Container>(find.byType(Container)).any((c) {
      final d = c.decoration;
      return d is BoxDecoration &&
          d.gradient is LinearGradient &&
          (d.gradient as LinearGradient).colors.contains(EzzyColors.navy);
    });
    expect(hasNavyGradient, isTrue);
  });
}
