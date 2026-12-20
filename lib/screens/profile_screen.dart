import 'package:flutter/material.dart';
import '../widgets/motion.dart';
import '../widgets/skeleton.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/driver_profile.dart';
import '../state/auth_provider.dart';
import '../state/duty_provider.dart';
import '../state/orders_provider.dart';
import '../state/profile_provider.dart';
import '../services/push_service.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/fmt.dart';
import '../widgets/notification_bell.dart';
import 'earnings_screen.dart';
import 'vehicles_documents_screen.dart';
import 'settings_screen.dart';
import 'help_screen.dart';
import 'info_screens.dart';

/// Profile tab: identity header, stats, account info and the settings/support
/// menu. Mirrors the PWA `driver_profile_pwa.html`.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = context.read<ProfileProvider>();
      if (p.profile == null) p.load();
    });
  }

  (String, FleetTone) _availability(String? a) => switch (a) {
        'available' => ('Available', FleetTone.success),
        'on_delivery' => ('On Delivery', FleetTone.info),
        'on_break' => ('On Break', FleetTone.warning),
        'returning' => ('Returning', FleetTone.info),
        _ => ('Offline', FleetTone.neutral),
      };

  Future<void> _pickAvatar() async {
    final profile = context.read<ProfileProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (x == null) return;
    final ok = await profile.uploadAvatar(x.path);
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(
        content: Text(ok ? 'Photo updated' : (profile.error ?? 'Could not update your photo.'))));
  }

  Future<void> _logout() async {
    final orders = context.read<OrdersProvider>();
    final duty = context.read<DutyProvider>();
    final push = context.read<PushService>();
    final auth = context.read<AuthProvider>();
    if (orders.pendingCount > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Unsynced changes'),
          content: Text('${orders.pendingCount} change(s) have not reached the server yet. '
              'Logging out now will lose them.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Stay')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Log out anyway')),
          ],
        ),
      );
      if (ok != true) return;
    }
    await duty.setOnDuty(false);
    await push.stop();
    await orders.reset();
    await auth.logout();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<ProfileProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          const NotificationBell(),
          IconButton(tooltip: 'Logout', onPressed: _logout, icon: const Icon(Icons.logout)),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(onRefresh: p.load, child: _body(p)),
    );
  }

  Widget _body(ProfileProvider p) {
    if (p.isLoading && p.profile == null) {
      return const SkeletonPage();
    }
    if (p.error != null && p.profile == null) {
      return ListView(children: [
        const SizedBox(height: 120),
        FleetEmpty(
          icon: Icons.cloud_off,
          title: 'Could not load profile',
          text: p.error,
          action: FilledButton(onPressed: p.load, child: const Text('Retry')),
        ),
      ]);
    }
    final d = p.profile;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (d != null) _header(d),
        const SizedBox(height: 16),
        if (d != null)
          Row(children: [
            Expanded(child: FleetCard(child: FleetStatTile(
              icon: Icons.star, tone: FleetTone.warning,
              value: rating5(d.rating).toStringAsFixed(1), label: '${d.ratingCount} ratings'))),
            const SizedBox(width: 12),
            Expanded(child: FleetCard(child: FleetStatTile(
              icon: Icons.directions_car, tone: FleetTone.info,
              value: '${d.vehicleCount}', label: 'Vehicles'))),
            const SizedBox(width: 12),
            Expanded(child: FleetCard(child: FleetStatTile(
              icon: Icons.description, tone: FleetTone.success,
              value: '${d.documentCount}', label: 'Documents'))),
          ]),
        const SizedBox(height: 16),
        FleetCard(
          title: 'Earnings & Finance',
          icon: Icons.account_balance_wallet,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Column(children: [
            FleetListItem(
              icon: Icons.payments, tone: FleetTone.success, title: 'My Earnings',
              subtitle: 'Wallet, transactions, settlements',
              onTap: () => Navigator.of(context).push(
                  EzzyPageRoute(builder: (_) => const EarningsScreen())),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        if (d != null) _account(d),
        const SizedBox(height: 16),
        FleetCard(
          title: 'Settings & Support',
          icon: Icons.settings,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Column(children: [
            FleetListItem(
              icon: Icons.directions_car, title: 'Vehicles & Documents',
              subtitle: 'View vehicles, upload documents',
              onTap: () => Navigator.of(context).push(
                  EzzyPageRoute(builder: (_) => const VehiclesDocumentsScreen())),
            ),
            Divider(height: 1, color: context.ez.surfaceBorder),
            FleetListItem(
              icon: Icons.tune, title: 'Settings', subtitle: 'Availability, account',
              onTap: () => Navigator.of(context).push(
                  EzzyPageRoute(builder: (_) => const SettingsScreen())),
            ),
            Divider(height: 1, color: context.ez.surfaceBorder),
            FleetListItem(
              icon: Icons.help_outline, title: 'Help & Support', subtitle: 'FAQ, contact us',
              onTap: () => Navigator.of(context).push(
                  EzzyPageRoute(builder: (_) => const HelpScreen())),
            ),
            Divider(height: 1, color: context.ez.surfaceBorder),
            FleetListItem(
              icon: Icons.info_outline, title: 'About', tone: FleetTone.neutral,
              onTap: () => Navigator.of(context).push(
                  EzzyPageRoute(builder: (_) => const AboutScreen())),
            ),
            Divider(height: 1, color: context.ez.surfaceBorder),
            FleetListItem(
              icon: Icons.gavel, title: 'Terms of Service', tone: FleetTone.neutral,
              onTap: () => Navigator.of(context).push(
                  EzzyPageRoute(builder: (_) => const TermsScreen())),
            ),
            Divider(height: 1, color: context.ez.surfaceBorder),
            FleetListItem(
              icon: Icons.logout, tone: FleetTone.danger, title: 'Logout', onTap: _logout),
          ]),
        ),
        const SizedBox(height: 24),
        const Center(
          child: Text('EZZY Delivery Driver v1.0.0',
              style: TextStyle(fontSize: 12, color: EzzyColors.grey400)),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _header(DriverProfile d) {
    final (availLabel, availTone) = _availability(d.availability);
    final initials = d.name.trim().isEmpty
        ? 'D'
        : d.name.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0]).join().toUpperCase();
    final hasPhoto = d.photoUrl != null && d.photoUrl!.isNotEmpty;
    return FleetWalletCard(
      child: Row(children: [
        Semantics(
          button: true,
          label: 'Change profile photo',
          child: GestureDetector(
            key: const Key('avatar_tap'),
            onTap: _pickAvatar,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 64, height: 64,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
                    image: hasPhoto
                        ? DecorationImage(
                            image: NetworkImage(d.photoUrl!), fit: BoxFit.cover)
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: hasPhoto
                      ? null
                      : Text(initials,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                ),
                Positioned(
                  right: -4, bottom: -4,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                        color: EzzyColors.gold, shape: BoxShape.circle),
                    child: const Icon(Icons.photo_camera, size: 14, color: EzzyColors.navy),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.name, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(d.code, style: const TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              FleetBadge(availLabel, tone: availTone),
              FleetBadge('⭐ ${rating5(d.rating).toStringAsFixed(1)}', tone: FleetTone.warning),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _account(DriverProfile d) => FleetCard(
        title: 'Account Information',
        icon: Icons.badge,
        child: Column(children: [
          _info(Icons.tag, 'Driver ID', '#${d.id}'),
          _info(Icons.phone, 'Phone', d.phone ?? 'Not set',
              onTap: (d.phone != null && d.phone!.isNotEmpty)
                  ? () => launchUrl(Uri(scheme: 'tel', path: d.phone))
                  : null),
          _info(Icons.email, 'Email', d.email ?? 'Not set'),
          if (d.languages != null && d.languages!.isNotEmpty)
            _info(Icons.language, 'Languages', d.languages!),
          _info(Icons.event, 'Member Since', shortDate(d.memberSince)),
        ]),
      );

  Widget _info(IconData icon, String label, String value, {VoidCallback? onTap}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Icon(icon, size: 18, color: EzzyColors.grey400),
          const SizedBox(width: 12),
          Text(label, style: const TextStyle(color: EzzyColors.grey500, fontSize: 13)),
          const Spacer(),
          GestureDetector(
            onTap: onTap,
            child: Text(value,
                style: TextStyle(
                    fontWeight: FontWeight.w600, fontSize: 13.5,
                    color: onTap != null ? EzzyColors.info : EzzyColors.grey900)),
          ),
        ]),
      );
}
