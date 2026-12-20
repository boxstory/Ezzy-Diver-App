import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/orders_provider.dart';
import '../state/duty_provider.dart';
import '../state/notifications_provider.dart';
import '../services/push_service.dart';
import '../widgets/fleet/fleet_widgets.dart';
import 'home_screen.dart';
import 'tasks_screen.dart';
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

  @override
  void initState() {
    super.initState();
    _orders = context.read<OrdersProvider>();
    _duty = context.read<DutyProvider>();
    _push = context.read<PushService>();
    _notifs = context.read<NotificationsProvider>();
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
    } else if (state == AppLifecycleState.paused) {
      _orders.stopAutoRefresh();
      _duty.pause();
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
          _Placeholder(icon: Icons.qr_code_scanner, title: 'Scan', text: 'Pickup scanning is coming soon.'),
          _Placeholder(icon: Icons.payments, title: 'COD', text: 'COD reconciliation is coming soon.'),
          ProfileScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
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

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title;
  final String text;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: FleetEmpty(icon: icon, title: '$title — coming soon', text: text),
      );
}
