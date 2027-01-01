import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ezzy_delivery/widgets/motion.dart';

void main() {
  testWidgets('EzzyPageRoute transitions to and lands on the target page',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(c).push(
                EzzyPageRoute<void>(builder: (_) => const Scaffold(body: Text('TARGET'))),
              ),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    ));

    expect(find.text('TARGET'), findsNothing);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('TARGET'), findsOneWidget);
  });

  testWidgets('FadeInUp eventually shows its child fully', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: FadeInUp(child: Text('CONTENT'))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('CONTENT'), findsOneWidget);
    final opacity = tester.widget<FadeTransition>(
      find.ancestor(of: find.text('CONTENT'), matching: find.byType(FadeTransition)).first,
    );
    expect(opacity.opacity.value, 1.0);
  });
}
