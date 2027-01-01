import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/theme.dart';

void main() {
  test('theme uses the PWA navy palette', () {
    expect(EzzyColors.navy, const Color(0xFF001F3F));
    expect(EzzyColors.gold, const Color(0xFFF7C000));
    expect(EzzyColors.success, const Color(0xFF10B981));
    expect(EzzyColors.warning, const Color(0xFFF59E0B));
    expect(EzzyColors.danger, const Color(0xFFEF4444));
    expect(EzzyColors.info, const Color(0xFF3B82F6));
    expect(ezzyTheme.colorScheme.primary, EzzyColors.navy);
    expect(ezzyTheme.scaffoldBackgroundColor, const Color(0xFFF8FAFC));
  });

  test('radii scale exposed', () {
    // Softened for the subtle-elevation pass: cards read gently, not boxy.
    expect(EzzyColors.radiusMd, 14.0);
    expect(EzzyColors.radiusLg, 18.0);
  });
}
