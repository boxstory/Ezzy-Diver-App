import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/widgets/motion.dart';

String _val(WidgetTester t) => t.widget<Text>(find.byType(Text)).data!;

void main() {
  testWidgets('CountUp animates from 0 up to the end value', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CountUp(100, builder: (_, v) => Text(v.toStringAsFixed(0))),
      ),
    ));
    await tester.pump(); // runs the post-frame start
    await tester.pump(const Duration(milliseconds: 250));
    final mid = double.parse(_val(tester));
    expect(mid > 0 && mid < 100, isTrue, reason: 'mid-animation value was $mid');
    await tester.pumpAndSettle();
    expect(_val(tester), '100');
  });

  testWidgets('CountUp with reduce-motion shows the end value immediately', (tester) async {
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: MaterialApp(
        home: Scaffold(
          body: CountUp(100, builder: (_, v) => Text(v.toStringAsFixed(0))),
        ),
      ),
    ));
    await tester.pump();
    expect(_val(tester), '100');
  });
}
