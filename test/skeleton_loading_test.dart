import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ezzy_delivery/services/mock_api_service.dart';
import 'package:ezzy_delivery/state/home_provider.dart';
import 'package:ezzy_delivery/state/notifications_provider.dart';
import 'package:ezzy_delivery/theme.dart';
import 'package:ezzy_delivery/widgets/skeleton.dart';
import 'package:ezzy_delivery/screens/home_screen.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget wrap(Widget child, MockApiService api) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => HomeProvider(api)),
          ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
        ],
        child: MaterialApp(theme: ezzyTheme, home: child),
      );

  testWidgets('HomeScreen shows shimmer skeletons while loading, not a bare spinner',
      (tester) async {
    await tester.pumpWidget(wrap(const HomeScreen(), MockApiService()));
    await tester.pump(); // run the post-frame load()
    await tester.pump(); // rebuild in the loading state

    expect(find.byType(EzzySkeleton), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    // Drain the mock delay so no timer is left pending.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
  });
}
