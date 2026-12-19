import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/auth_provider.dart';
import '../state/orders_provider.dart';
import '../state/duty_provider.dart';
import '../services/location_service.dart';
import '../services/push_service.dart';
import '../widgets/task_card.dart';
import '../widgets/ezzy_logo.dart';
import 'report_screen.dart';
import 'info_screens.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with WidgetsBindingObserver {
  int _tab = 0; // 0 Assigned, 1 Completed, 2 Report
  StreamSubscription<String>? _sub;
  late final OrdersProvider _orders;
  late final DutyProvider _duty;
  late final PushService _push;

  @override
  void initState() {
    super.initState();
    _orders = context.read<OrdersProvider>();
    _duty = context.read<DutyProvider>();
    _push = context.read<PushService>();
    WidgetsBinding.instance.addObserver(this);
    _sub = _orders.messages.listen((m) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _orders.fetch();
      _orders.startAutoRefresh();
      _duty.restore();
      _push.start(() => _orders.fetch(silent: true));
    });
  }

  /// Refresh when the driver comes back to the app; pause polling in background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _orders.fetch(silent: true);
      _orders.startAutoRefresh();
      _duty.resume();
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

  Future<void> _logout(AuthProvider auth) async {
    if (_orders.pendingCount > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Unsynced changes'),
          content: Text('${_orders.pendingCount} change(s) have not reached the server yet. '
              'Logging out now will lose them.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Stay')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Log out anyway')),
          ],
        ),
      );
      if (ok != true) return;
    }
    await _duty.setOnDuty(false);
    await _push.stop();
    await _orders.reset();
    await auth.logout();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final ordersP = context.watch<OrdersProvider>();
    final duty = context.watch<DutyProvider>();

    Widget body;
    if (ordersP.isLoading && ordersP.orders.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (ordersP.error != null && ordersP.orders.isEmpty) {
      body = Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(ordersP.error!, style: const TextStyle(color: Colors.red)),
        TextButton(onPressed: ordersP.fetch, child: const Text('Retry')),
      ]));
    } else if (_tab == 2) {
      body = ReportScreen(orders: ordersP.completed);
    } else {
      final list = _tab == 0 ? ordersP.assigned : ordersP.completed;
      body = RefreshIndicator(
        onRefresh: ordersP.fetch,
        child: list.isEmpty
            ? ListView(children: const [
                SizedBox(height: 120),
                Center(child: Text('No orders to display for this filter.', style: TextStyle(color: Colors.black54))),
              ])
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length + 1,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) => i == list.length ? const _Footer() : TaskCard(order: list[i]),
              ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.local_shipping, color: Color(0xFFEAB308)),
          SizedBox(width: 8),
          Text('EZZY Delivery', style: TextStyle(fontWeight: FontWeight.bold)),
        ]),
        actions: [
          Tooltip(
            message: duty.onDuty ? 'On duty: sharing location' : 'Off duty',
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(duty.onDuty ? Icons.gps_fixed : Icons.gps_off, size: 18,
                  color: duty.onDuty ? Colors.green : Colors.black38),
              Switch(
                value: duty.onDuty,
                onChanged: (v) async {
                  await duty.setOnDuty(v);
                  if (!context.mounted || !v || duty.onDuty) return;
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
          ),
          if (ordersP.pendingCount > 0)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: ActionChip(
                avatar: const Icon(Icons.cloud_upload, size: 18),
                label: Text('${ordersP.pendingCount}'),
                tooltip: 'Changes waiting to sync. Tap to retry.',
                onPressed: ordersP.fetch,
              ),
            ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.account_circle),
            onSelected: (v) {
              if (v == 'about') Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutScreen()));
              if (v == 'terms') Navigator.push(context, MaterialPageRoute(builder: (_) => const TermsScreen()));
              if (v == 'logout') _logout(auth);
            },
            itemBuilder: (_) => [
              PopupMenuItem(enabled: false, child: ListTile(
                  title: Text(auth.user?.name ?? ''), subtitle: Text(auth.user?.email ?? ''))),
              const PopupMenuDivider(),
              const PopupMenuItem(value: 'about', child: Text('About')),
              const PopupMenuItem(value: 'terms', child: Text('Terms')),
              const PopupMenuItem(value: 'logout', child: Text('Logout')),
            ],
          ),
        ],
      ),
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.assignment), label: 'Assigned'),
          NavigationDestination(icon: Icon(Icons.task_alt), label: 'Completed'),
          NavigationDestination(icon: Icon(Icons.summarize), label: 'Report'),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Column(children: [
          EzzyLogo(size: 32),
          SizedBox(height: 6),
          Text('EZZY Delivery | WAY WISHES REACH YOU', style: TextStyle(fontSize: 11, color: Colors.black38)),
        ]),
      );
}
