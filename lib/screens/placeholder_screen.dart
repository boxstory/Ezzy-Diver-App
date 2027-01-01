import 'package:material_ui/material_ui.dart';
import '../widgets/fleet/fleet_widgets.dart';

/// A "coming soon" tab body for features that land in a later phase
/// (Scan, COD). Kept as its own widget so the real screen drops in cleanly.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key, required this.icon, required this.title, this.text});
  final IconData icon;
  final String title;
  final String? text;

  @override
  Widget build(BuildContext context) {
    return FleetEmpty(
      icon: icon,
      title: title,
      text: text ?? 'This feature is coming in a future update.',
    );
  }
}
