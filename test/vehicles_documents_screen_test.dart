import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ezzy_delivery/services/api_service.dart';
import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/state/profile_provider.dart';
import 'package:ezzy_delivery/screens/vehicles_documents_screen.dart';

void main() {
  Widget wrap(ApiService api) => MultiProvider(
        providers: [
          Provider<ApiService>.value(value: api),
          ChangeNotifierProvider(create: (_) => ProfileProvider(api)),
        ],
        child: const MaterialApp(home: VehiclesDocumentsScreen()),
      );

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
  }

  testWidgets('renders vehicles and documents from the profile', (tester) async {
    await tester.pumpWidget(wrap(MockApiService()));
    await settle(tester);
    expect(find.text('Motorcycle'), findsOneWidget);
    expect(find.textContaining('QA-12345'), findsOneWidget);
    expect(find.text('QID'), findsWidgets);
    expect(find.text('Driving License'), findsWidgets);
  });

  testWidgets('submitting the upload form shows a success snackbar', (tester) async {
    await tester.pumpWidget(wrap(MockApiService()));
    await settle(tester);

    await tester.enterText(find.byKey(const Key('doc_number')), 'DOC-555');
    await tester.pump();

    final upload = find.widgetWithText(FilledButton, 'Upload document');
    await tester.ensureVisible(upload);
    await tester.pump();
    await tester.tap(upload);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600)); // upload resolves
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400)); // profile reload
    await tester.pump();

    expect(find.byType(SnackBar), findsOneWidget);
  });
}
