import 'package:material_ui/material_ui.dart';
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

    expect(find.text("Ezzy uses Android's Phone permission, which includes access to your call log, to record the duration and result of calls you make to customers from an order. This is kept as delivery evidence for the office."), findsOneWidget);
    expect(
      find.text(callLogConsentText),
      findsOneWidget,
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(done, isTrue);
    expect(find.byType(AlertDialog), findsNothing);
  });
}
