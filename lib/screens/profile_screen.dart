import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../widgets/motion.dart';
import '../widgets/skeleton.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config.dart';
import '../models/driver_profile.dart';
import '../state/auth_provider.dart';
import '../state/duty_provider.dart';
import '../state/orders_provider.dart';
import '../state/profile_provider.dart';
import '../services/location_service.dart';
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

  /// On/off-duty control. Moved here from the Tasks app bar so there is one place
  /// to go on duty, and status updates on every other screen are gated on it.
  Widget _dutyCard(DutyProvider duty) {
    final on = duty.onDuty;
    final tone = on ? EzzyColors.success : EzzyColors.danger;
    final ez = context.ez;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Off duty is a state the driver must act on (deliveries are locked), so the
    // whole card is highlighted red — a red tint and a red border — not just the
    // icon. On duty it is a normal surface card.
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: on ? ez.surface : EzzyColors.danger.withValues(alpha: isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
        border: Border.all(
          color: on ? ez.surfaceBorder : EzzyColors.danger.withValues(alpha: 0.55),
          width: on ? 1 : 1.5,
        ),
        boxShadow: ez.shadow,
      ),
      padding: const EdgeInsets.all(EzzyColors.cardPadding),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            // On a red-tinted card the usual red chip blends in, so off duty the
            // chip is solid red with a white icon to stay crisp.
            color: on ? tone.withValues(alpha: 0.12) : tone,
            borderRadius: BorderRadius.circular(EzzyColors.radiusSm),
          ),
          child: Icon(on ? Icons.gps_fixed : Icons.gps_off, color: on ? tone : Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(on ? 'On duty' : 'Off duty',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: context.ez.textStrong)),
            const SizedBox(height: 2),
            Text(on ? 'Sharing your location with the office' : 'Go on duty to update deliveries',
                style: TextStyle(fontSize: 13, color: context.ez.textMuted)),
          ]),
        ),
        Switch(
          value: on,
          onChanged: (v) async {
            final profile = context.read<ProfileProvider>();
            await duty.setOnDuty(v);
            if (duty.onDuty == v) unawaited(profile.followDuty(v));
            if (!mounted || !v || duty.onDuty) return;
            final msg = duty.state == LocationState.servicesDisabled
                ? 'Turn on location (GPS) to go on duty.'
                : 'Location permission is needed to go on duty.';
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(msg),
              action: SnackBarAction(label: 'Settings', onPressed: LocationService.openSettings),
            ));
          },
        ),
      ]),
    );
  }

  Future<void> _pickAvatar() async {
    final profile = context.read<ProfileProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final XFile? x;
    try {
      x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80);
    } catch (_) {
      // pickImage throws (PlatformException) on denied gallery permission or a
      // picker already open; tell the driver instead of failing silently.
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('Could not open the photo gallery.')));
      return;
    }
    if (x == null) return;
    final ok = await profile.uploadAvatar(x.path);
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(
        content: Text(ok ? 'Photo updated' : (profile.error ?? 'Could not update your photo.'))));
  }

  Future<void> _dial(String phone) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ok = await launchUrl(Uri(scheme: 'tel', path: phone));
      if (!ok && mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('No phone app to place the call.')));
      }
    } catch (_) {
      // launchUrl throws when the platform has no dialer (e.g. a tablet).
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('Could not place the call.')));
    }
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
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Log out?'),
          content: Text(orders.hasActiveDelivery
              ? 'You still have an order on the road. The office will stop seeing where you are.'
              : 'You will not get new orders on this phone until you sign in again.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Stay')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Log out')),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await duty.setOnDuty(false);
      await push.stop();
      await orders.reset();
    } catch (_) {
      // Best-effort teardown; sign out regardless so the driver is never stuck
      // logged in because one teardown step threw.
    }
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
        _dutyCard(context.watch<DutyProvider>()),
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
        Center(
          child: Text('EZZYGO Delivery Driver v${AppConfig.version}',
              style: TextStyle(fontSize: 12, color: context.ez.textMuted)),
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
    final canEdit = context.read<ProfileProvider>().canEditProfile;
    final hasPhoto = d.photoUrl != null && d.photoUrl!.isNotEmpty;
    return FleetWalletCard(
      child: Row(children: [
        Semantics(
          button: canEdit,
          label: canEdit ? 'Change profile photo' : 'Profile photo',
          child: GestureDetector(
            key: const Key('avatar_tap'),
            onTap: canEdit ? _pickAvatar : null,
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
                if (canEdit) Positioned(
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
                  ? () => _dial(d.phone!)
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
          Icon(icon, size: 18, color: context.ez.textFaint),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(color: context.ez.textMuted, fontSize: 13)),
          const Spacer(),
          GestureDetector(
            onTap: onTap,
            child: Text(value,
                style: TextStyle(
                    fontWeight: FontWeight.w600, fontSize: 13.5,
                    color: onTap != null ? EzzyColors.info : context.ez.textStrong)),
          ),
        ]),
      );
}
