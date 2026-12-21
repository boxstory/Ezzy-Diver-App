import 'package:flutter/material.dart';
import '../theme.dart';

/// Placeholder logo. Replace with Image.asset('assets/logo.png') once you add the real logo.
class EzzyLogo extends StatelessWidget {
  const EzzyLogo({super.key, this.size = 64});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(color: EzzyColors.navy, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Text('E',
            style: TextStyle(
                fontSize: size * 0.55, fontWeight: FontWeight.w900, color: EzzyColors.gold)),
      );
}
