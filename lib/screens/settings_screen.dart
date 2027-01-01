import 'package:material_ui/material_ui.dart';
import '../widgets/motion.dart';
import 'package:provider/provider.dart';
import '../config.dart';
import '../state/profile_provider.dart';
import '../state/theme_provider.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/update_dialog.dart';
import 'help_screen.dart';

/// Driver settings. The main control is availability status, which POSTs to
/// `driver/status/`. Mirrors the PWA `driver_settings_pwa.html`.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // value -> (label, dot color)
  static const _choices = [
    ('available', 'Available', EzzyColors.success),
    ('on_delivery', 'On Delivery', EzzyColors.info),
    ('on_break', 'On Break', EzzyColors.warning),
    ('returning', 'Returning', EzzyColors.info),
    ('offline', 'Offline', EzzyColors.grey400),
  ];

  bool _checkingUpdate = false;

  Future<void> _checkForUpdates() async {
    if (_checkingUpdate) return;
    setState(() => _checkingUpdate = true);
    try {
      await checkForUpdatesAndPrompt(context);
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = context.read<ProfileProvider>();
      if (p.profile == null) p.load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<ProfileProvider>();
    final current = p.profile?.availability ?? 'offline';
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FleetCard(
            title: 'Availability Status',
            icon: Icons.circle,
            child: Column(children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text('Set whether you are available for new deliveries.',
                    style: TextStyle(color: context.ez.textMuted, fontSize: 13)),
              ),
              const SizedBox(height: 12),
              ..._choices.map((c) {
                final selected = c.$1 == current;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(EzzyColors.radiusSm),
                    onTap: p.savingAvailability || selected
                        ? null
                        : () => context.read<ProfileProvider>().setAvailability(c.$1),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      decoration: BoxDecoration(
                        color: selected
                            ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.08)
                            : null,
                        borderRadius: BorderRadius.circular(EzzyColors.radiusSm),
                        border: Border.all(
                            color: selected
                                ? Theme.of(context).colorScheme.primary
                                : context.ez.surfaceBorder),
                      ),
                      child: Row(children: [
                        Container(width: 10, height: 10,
                            decoration: BoxDecoration(color: c.$3, shape: BoxShape.circle)),
                        const SizedBox(width: 12),
                        Text(c.$2,
                            style: TextStyle(
                                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                color: context.ez.textStrong)),
                        const Spacer(),
                        if (selected && p.savingAvailability)
                          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        else if (selected)
                          Icon(Icons.check_circle, color: Theme.of(context).colorScheme.primary, size: 20),
                      ]),
                    ),
                  ),
                );
              }),
              if (p.error != null) ...[
                const SizedBox(height: 4),
                Text(p.error!, style: const TextStyle(color: EzzyColors.danger, fontSize: 12)),
              ],
            ]),
          ),
          const SizedBox(height: 16),
          FleetCard(
            title: 'Appearance',
            icon: Icons.brightness_6,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Choose how the app looks.',
                      style: TextStyle(color: context.ez.textMuted, fontSize: 13)),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                          value: ThemeMode.light, icon: Icon(Icons.light_mode), label: Text('Light')),
                      ButtonSegment(
                          value: ThemeMode.system, icon: Icon(Icons.brightness_auto), label: Text('System')),
                      ButtonSegment(
                          value: ThemeMode.dark, icon: Icon(Icons.dark_mode), label: Text('Dark')),
                    ],
                    selected: {context.watch<ThemeProvider>().mode},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) =>
                        context.read<ThemeProvider>().setMode(s.first),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FleetCard(
            title: 'App',
            icon: Icons.info_outline,
            child: Column(children: [
              _row('Version', AppConfig.version),
              _row('Driver ID', '#${p.profile?.id ?? '-'}'),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _checkingUpdate ? null : _checkForUpdates,
                  icon: _checkingUpdate
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.system_update),
                  label: Text(_checkingUpdate
                      ? 'Checking\u2026'
                      : 'Check for updates'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                      EzzyPageRoute(builder: (_) => const HelpScreen())),
                  icon: const Icon(Icons.help_outline),
                  label: const Text('Help & Support'),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Text(label, style: TextStyle(color: context.ez.textMuted, fontSize: 13)),
          const Spacer(),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
        ]),
      );
}
