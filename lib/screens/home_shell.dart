import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/orders_provider.dart';
import '../state/duty_provider.dart';
import '../state/notifications_provider.dart';
import '../services/push_service.dart';
import '../services/contact/contact_tracker.dart';
import '../widgets/motion.dart';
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
  StreamSubscription<String>? _sub;
  late final OrdersProvider _orders;
  late final DutyProvider _duty;
  late final PushService _push;
  late final NotificationsProvider _notifs;
  late final ContactTracker _tracker;

  @override
  void initState() {
    super.initState();
    _orders = context.read<OrdersProvider>();
    _duty = context.read<DutyProvider>();
    _push = context.read<PushService>();
    _notifs = context.read<NotificationsProvider>();
    _tracker = context.read<ContactTracker>();
    WidgetsBinding.instance.addObserver(this);
    _sub = _orders.messages.listen((m) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _orders.fetch();
      _orders.startAutoRefresh();
      _duty.restore();
      _push.start(() => _orders.fetch(silent: true));
      _notifs.load();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _orders.fetch(silent: true);
      _orders.startAutoRefresh();
      _duty.resume();
      _notifs.load();
      _reconcileContacts();
    } else if (state == AppLifecycleState.paused) {
      _orders.stopAutoRefresh();
      _duty.pause();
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
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final assigned = context.watch<OrdersProvider>().assigned.length;
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [
          HomeScreen(),
          TasksScreen(),
          ScanScreen(),
          CodScreen(),
          ProfileScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          if (i != _index) Haptics.selection();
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
    );
  }
}
