import 'package:material_ui/material_ui.dart';

/// EZZYGO Delivery brand logo (yellow circle + shopping bag wordmark).
/// Source art: assets/images/ezzygo_logo.png.
class EzzyLogo extends StatelessWidget {
  const EzzyLogo({super.key, this.size = 64});
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/images/ezzygo_logo.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        semanticLabel: 'EZZYGO Delivery',
      );
}
