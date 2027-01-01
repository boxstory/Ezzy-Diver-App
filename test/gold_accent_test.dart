import 'package:material_ui/material_ui.dart';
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

  testWidgets('FleetWalletCard paints a gold radial glow layer', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: FleetWalletCard(child: SizedBox(width: 200, height: 80)),
      ),
    ));
    final hasGoldGlow = tester.widgetList<Container>(find.byType(Container)).any((c) {
      final d = c.decoration;
      if (d is! BoxDecoration || d.gradient is! RadialGradient) return false;
      return (d.gradient as RadialGradient).colors.any((col) =>
          col.r == EzzyColors.gold.r && col.g == EzzyColors.gold.g && col.b == EzzyColors.gold.b);
    });
    expect(hasGoldGlow, isTrue, reason: 'expected a gold-derived RadialGradient glow');
  });
}
