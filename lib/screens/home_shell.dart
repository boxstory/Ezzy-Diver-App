import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../state/auth_provider.dart';
import '../state/earnings_provider.dart';
import '../state/orders_provider.dart';
import '../state/profile_provider.dart';
import '../state/duty_provider.dart';
import '../state/home_provider.dart';
import '../state/notifications_provider.dart';
import '../models/order.dart';
import '../services/proof_camera.dart';
import '../services/push_service.dart';
import '../services/contact/contact_tracker.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import '../widgets/motion.dart';
import '../widgets/task_widgets.dart';
import '../widgets/top_notice.dart';
import 'home_screen.dart';
import 'tasks_screen.dart';
import 'scan_screen.dart';
import 'cod_screen.dart';
import 'profile_screen.dart';

/// The app's root once signed in: a 5-tab bottom-nav shell
/// (Home / Tasks / Scan / COD / Profile) mirroring the driver PWA. It owns the
/// cross-tab lifecycle (order polling, duty GPS, push, notification badge);
/// Earnings and Notifications are pushed pages reached from within the tabs.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;
  int _tasksOpened = 0;
  StreamSubscription<String>? _sub;
  late final OrdersProvider _orders;
  late final DutyProvider _duty;
  late final PushService _push;
  late final NotificationsProvider _notifs;
  late final ContactTracker _tracker;
  AuthProvider? _auth;

  /// Signs the driver out after this long with no interaction, so an unattended
  /// open phone doesn't leave customer details on screen. It only counts while
  /// the app is in the foreground — a driver who backgrounds the app to
  /// navigate is never logged out mid-shift — and the queued (now encrypted)
  /// work is kept, not wiped, so nothing is lost.
  static const _idleTimeout = Duration(minutes: 30);
  Timer? _idleTimer;
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    _orders = context.read<OrdersProvider>();
    _duty = context.read<DutyProvider>();
    _push = context.read<PushService>();
    _notifs = context.read<NotificationsProvider>();
    _tracker = context.read<ContactTracker>();
    _auth = context.read<AuthProvider?>();
    WidgetsBinding.instance.addObserver(this);
    _resetIdleTimer();
    _sub = _orders.messages.listen((m) {
      if (mounted) showTopNotice(context, m);
    });
    // A new sign-in: the last driver's name, money and profile must not show.
    context.read<HomeProvider>().reset();
    context.read<ProfileProvider?>()?.reset();
    context.read<EarningsProvider?>()?.reset();
    _notifs.reset();
    final driverId = context.read<AuthProvider?>()?.user?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (driverId != null) await _orders.claim(driverId);
      if (!mounted) return;
      _orders.fetch().then((_) => _finishPhoto());
      _orders.startAutoRefresh();
      _duty.restore();
      _push.start(() => _orders.fetch(silent: true), onNewOrder: _announce, onOpened: _showTasks);
      _notifs.load();
    });
  }

  /// The app was closed while the delivery photo was being taken: go on with it.
  Future<void> _finishPhoto() async {
    final photo = await ProofCamera.recover();
    if (photo == null || !mounted) return;
    final order = _orders.orders
        .where((o) => o.id == photo.orderId && o.status == OrderStatus.inProgress)
        .firstOrNull;
    if (order == null) return;
    showTopNotice(context, 'Your photo for ${order.displayNumber} is here. Check it and confirm.');
    await taskDeliver(context, order, again: ProofResult(photo.path));
  }

  void _showTasks() {
    if (mounted) setState(() => _index = 1);
  }

  /// Restarts the inactivity countdown; called on every touch and on resume.
  void _resetIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer(_idleTimeout, _autoLogout);
  }

  /// Fired when the app sat untouched in the foreground for [_idleTimeout].
  Future<void> _autoLogout() async {
    if (_loggingOut || _auth == null) return;
    _loggingOut = true;
    _idleTimer?.cancel();
    try {
      await _duty.setOnDuty(false);
      await _push.stop();
    } catch (_) {
      // Best-effort teardown; sign out regardless so a thrown step never leaves
      // the driver logged in.
    }
    // Signing out returns the app to the login screen (main.dart). The order
    // cache and offline queue are encrypted at rest and kept for the next
    // sign-in, so no queued delivery or its cash is lost.
    await _auth!.logout();
  }

  /// Parcels to bring back are under Active, the tab Tasks starts on.
  void _showParcels() => setState(() {
        _tasksOpened++;
        _index = 1;
      });

  /// The app is open, so Android stays quiet: say it here.
  void _announce(String title) {
    if (!mounted) return;
    SystemSound.play(SystemSoundType.alert);
    HapticFeedback.heavyImpact();
    showTopNotice(context, title,
        action: 'View', onAction: _showTasks, duration: const Duration(seconds: 8), bottom: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _orders.fetch(silent: true);
      _orders.startAutoRefresh();
      _duty.resume();
      _notifs.load();
      _reconcileContacts();
      _resetIdleTimer();
    } else if (state == AppLifecycleState.paused) {
      _orders.stopAutoRefresh();
      _duty.pause();
      // Don't count idle time while backgrounded — the driver may be navigating.
      _idleTimer?.cancel();
    }
  }

  /// Turns call-log evidence for tapped Call buttons into contact records.
  /// Best-effort and informational; never throws into the lifecycle callback.
  bool _reconciling = false;

  Future<void> _reconcileContacts() async {
    if (_reconciling) return;
    _reconciling = true;
    try {
      final results = await _tracker.reconcile();
      for (final r in results) {
        await _orders.logContact(r.orderId, r.attempts,
            outcome: r.outcome, trackingUnavailable: r.trackingUnavailable);
      }
    } catch (_) {
    } finally {
      _reconciling = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _orders.stopAutoRefresh();
    _duty.release();
    _sub?.cancel();
    _idleTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final assigned = context.watch<OrdersProvider>().assigned.length;
    // Off duty, every tab but Profile shows a banner: status updates are locked
    // until the driver goes on duty, and the switch lives on Profile.
    final offDuty = !context.watch<DutyProvider>().onDuty && _index != 4;
    final pages = IndexedStack(
      index: _index,
      children: [
        HomeScreen(onSeeParcels: _showParcels),
        TasksScreen(key: ValueKey(_tasksOpened)),
        const ScanScreen(),
        const CodScreen(),
        const ProfileScreen(),
      ],
    );
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _resetIdleTimer(),
      child: Scaffold(
      body: offDuty
          ? Column(children: [
              _OffDutyBanner(onGoOnDuty: () => setState(() => _index = 4)),
              // The banner took the status-bar inset; stop nested pages re-adding it.
              Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: pages)),
            ])
          : pages,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          if (i != _index) Haptics.selection();
          // Home and COD show money: a delivery just made must not leave them stale.
          final home = context.read<HomeProvider>();
          if (i != _index && (i == 0 || i == 3) && home.stats != null && !home.isLoading) home.load();
          setState(() => _index = i);
        },
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: assigned > 0,
              label: Text('$assigned'),
              child: const Icon(Icons.list_alt_outlined),
            ),
            selectedIcon: const Icon(Icons.list_alt),
            label: 'Tasks',
          ),
          const NavigationDestination(icon: Icon(Icons.qr_code_scanner_outlined), selectedIcon: Icon(Icons.qr_code_scanner), label: 'Scan'),
          const NavigationDestination(icon: Icon(Icons.payments_outlined), selectedIcon: Icon(Icons.payments), label: 'COD'),
          const NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
      ),
    );
  }
}

/// Shown above every tab but Profile while off duty: deliveries can't be updated
/// until the driver goes on duty. The action jumps to Profile, where the switch is.
class _OffDutyBanner extends StatelessWidget {
  const _OffDutyBanner({required this.onGoOnDuty});
  final VoidCallback onGoOnDuty;

  @override
  Widget build(BuildContext context) => Material(
        color: EzzyColors.danger.withValues(alpha: 0.12),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            child: Row(children: [
              const Icon(Icons.gps_off, size: 20, color: EzzyColors.danger),
              const SizedBox(width: 10),
              const Expanded(
                child: Text("You're off duty — deliveries are locked. Go on duty to continue.",
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: EzzyColors.navy)),
              ),
              TextButton(onPressed: onGoOnDuty, child: const Text('Go on duty')),
            ]),
          ),
        ),
      );
}
