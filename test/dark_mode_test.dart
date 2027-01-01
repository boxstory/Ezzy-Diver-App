import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ezzy_delivery/theme.dart';
import 'package:ezzy_delivery/widgets/fleet/fleet_widgets.dart';

Widget _app(ThemeMode mode, Widget child) => MaterialApp(
      theme: ezzyTheme,
      darkTheme: ezzyDarkTheme,
      themeMode: mode,
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('dark theme resolves dark tokens via context.ez', (tester) async {
    late EzzyTokens tok;
    await tester.pumpWidget(_app(
      ThemeMode.dark,
      Builder(builder: (c) {
        tok = c.ez;
        return const SizedBox();
      }),
    ));
    expect(tok.isDark, isTrue);
    expect(tok.surface, EzzyColors.darkSurface);
    expect(tok.scaffold, EzzyColors.darkScaffold);
    expect(tok.textStrong, EzzyColors.darkTextStrong);
  });

  testWidgets('light theme resolves light tokens via context.ez', (tester) async {
    late EzzyTokens tok;
    await tester.pumpWidget(_app(
      ThemeMode.light,
      Builder(builder: (c) {
        tok = c.ez;
        return const SizedBox();
      }),
    ));
    expect(tok.isDark, isFalse);
    expect(tok.surface, EzzyColors.surface);
    expect(tok.textStrong, EzzyColors.navy);
  });

  testWidgets('FleetCard paints the dark surface in dark mode', (tester) async {
    await tester.pumpWidget(_app(
      ThemeMode.dark,
      const FleetCard(child: Text('hi')),
    ));
    final container = tester.widget<Container>(
      find.ancestor(of: find.text('hi'), matching: find.byType(Container)).first,
    );
    final deco = container.decoration as BoxDecoration;
    expect(deco.color, EzzyColors.darkSurface);
    expect((deco.border as Border).top.color, EzzyColors.darkBorder);
  });
}
