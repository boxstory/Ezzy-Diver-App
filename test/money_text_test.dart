import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/widgets/fmt.dart';

void main() {
  testWidgets('MoneyText renders the amount with a QAR suffix', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: MoneyText('1234.50'))),
    );
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.data, '1,234.50 QAR');
  });

  testWidgets('MoneyText uses tabular figures', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: MoneyText('1234.50'))),
    );
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.style!.fontFeatures!.any((f) => f.feature == 'tnum'), isTrue);
  });

  testWidgets('MoneyText honors a custom suffix and color', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: MoneyText('50', suffix: '', color: Color(0xFF123456))),
      ),
    );
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.data, '50.00');
    expect(text.style!.color, const Color(0xFF123456));
  });
}
