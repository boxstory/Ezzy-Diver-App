import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/theme.dart';
import 'package:ezzy_delivery/widgets/fleet/fleet_widgets.dart';

/// Review-Focus coverage for the premium-UI polish branch: large text scale
/// (type tokens must not clip) and RTL (the gold glow must mirror).
void main() {
  testWidgets('stat tiles survive a 1.5x text scale without overflow', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
        child: MaterialApp(
          theme: ezzyTheme,
          home: const Scaffold(
            body: SizedBox(
              width: 360,
              child: Row(
                children: [
                  Expanded(
                    child: FleetStatTile(
                        icon: Icons.payments, value: '1234.00', label: 'This Period (QAR)')),
                  SizedBox(width: 12),
                  Expanded(
                    child: FleetStatTile(
                        icon: Icons.account_balance_wallet, value: '567.00', label: 'To Settle (QAR)')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // No RenderFlex overflow or layout assertion fired while painting at 1.5x.
    expect(tester.takeException(), isNull);
    expect(find.text('1234.00'), findsOneWidget);
    expect(find.text('This Period (QAR)'), findsOneWidget);
  });

  testWidgets('wallet gold glow is positioned directionally so it mirrors under RTL', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: FleetWalletCard(child: SizedBox(width: 200, height: 80)),
        ),
      ),
    ));

    // Absolute Positioned(right:) would pin the glow to the right in every
    // direction; PositionedDirectional(end:) flips it to the left under RTL.
    expect(find.byType(PositionedDirectional), findsOneWidget);
  });
}
