import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/widgets/task_widgets.dart';

void main() {
  testWidgets('consent dialog shows spec copy and resolves on Continue', (tester) async {
    var done = false;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async {
            await showCallLogConsentDialog(context);
            done = true;
          },
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(
      find.text('Ezzy records how long your calls to customers last, so the office '
          'can confirm you tried to reach them. Only calls you make from an order '
          'are recorded \u2014 never your personal calls.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(done, isTrue);
    expect(find.byType(AlertDialog), findsNothing);
  });
}
