import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/widgets/motion.dart';

void main() {
  testWidgets('PressableScale fires onTap', (tester) async {
    var tapped = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: PressableScale(onTap: () => tapped = true, child: const Text('Press')),
        ),
      ),
    ));
    await tester.tap(find.text('Press'));
    expect(tapped, isTrue);
  });

  testWidgets('normal motion uses the animated path', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: PressableScale(onTap: () {}, child: const Text('Press'))),
    ));
    expect(find.byKey(const ValueKey('pressable-animated')), findsOneWidget);
    expect(find.byKey(const ValueKey('pressable-static')), findsNothing);
  });

  testWidgets('reduce-motion uses the static (non-animated) path', (tester) async {
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: MaterialApp(
        home: Scaffold(body: PressableScale(onTap: () {}, child: const Text('Press'))),
      ),
    ));
    expect(find.byKey(const ValueKey('pressable-static')), findsOneWidget);
    expect(find.byKey(const ValueKey('pressable-animated')), findsNothing);
  });
}
