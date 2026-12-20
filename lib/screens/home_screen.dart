import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/driver_stats.dart';
import '../state/home_provider.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/fmt.dart';
import '../widgets/notification_bell.dart';
import 'earnings_screen.dart';

/// Home tab: greeting, wallet hero, today's stats, this-week performance and a
/// short recent-activity list. Mirrors the PWA home dashboard.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = context.read<HomeProvider>();
      if (p.stats == null) p.load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<HomeProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.local_shipping, color: EzzyColors.gold),
          SizedBox(width: 8),
          Text('EZZY Delivery', style: TextStyle(fontWeight: FontWeight.bold)),
        ]),
        actions: const [NotificationBell(), SizedBox(width: 4)],
      ),
      body: RefreshIndicator(onRefresh: p.load, child: _body(p)),
    );
  }

  Widget _body(HomeProvider p) {
    if (p.isLoading && p.stats == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (p.error != null && p.stats == null) {
      return ListView(children: [
        const SizedBox(height: 120),
        FleetEmpty(
          icon: Icons.cloud_off,
          title: 'Could not load',
          text: p.error,
          action: FilledButton(onPressed: p.load, child: const Text('Retry')),
        ),
      ]);
    }
    final s = p.stats ?? const DriverStats();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Hello${s.driverName.isNotEmpty ? ', ${s.driverName}' : ''} 👋',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: EzzyColors.navy)),
        const SizedBox(height: 4),
        const Text("Here's your day at a glance.", style: TextStyle(color: EzzyColors.grey500)),
        const SizedBox(height: 16),
        _wallet(context, s),
        const SizedBox(height: 16),
        const SectionHeader("Today"),
        Row(children: [
          Expanded(child: FleetCard(child: FleetStatTile(
            icon: Icons.inventory_2, tone: FleetTone.info, value: '${s.todayTotal}', label: 'Total'))),
          const SizedBox(width: 12),
          Expanded(child: FleetCard(child: FleetStatTile(
            icon: Icons.check_circle, tone: FleetTone.success, value: '${s.todayCompleted}', label: 'Done'))),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: FleetCard(child: FleetStatTile(
            icon: Icons.local_shipping, tone: FleetTone.warning, value: '${s.todayInProgress}', label: 'Active'))),
          const SizedBox(width: 12),
          Expanded(child: FleetCard(child: FleetStatTile(
            icon: Icons.pending_actions, tone: FleetTone.neutral, value: '${s.todayPending}', label: 'Pending'))),
        ]),
        const SizedBox(height: 16),
        const SectionHeader("This week"),
        FleetCard(
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            _mini('${s.totalDeliveries}', 'Deliveries'),
            _mini('${s.successRate.toStringAsFixed(0)}%', 'Success'),
            _mini('⭐ ${rating5(s.customerRating).toStringAsFixed(1)}', 'Rating'),
          ]),
        ),
        const SizedBox(height: 16),
        FleetCard(
          title: 'Recent activity',
          icon: Icons.history,
          action: TextButton(
            onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const EarningsScreen())),
            child: const Text('Earnings'),
          ),
          child: p.recent.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('No recent activity.', style: TextStyle(color: EzzyColors.grey500)))
              : Column(children: [
                  for (final t in p.recent)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(t.typeDisplay, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                            Text(dateTimeShort(t.createdAt),
                                style: const TextStyle(fontSize: 11, color: EzzyColors.grey400)),
                          ]),
                        ),
                        Text('${t.amount.trim().startsWith('-') ? '' : '+'}${amount2(t.amount)}',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: t.amount.trim().startsWith('-') ? EzzyColors.danger : EzzyColors.success)),
                      ]),
                    ),
                ]),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _mini(String value, String label) => Column(children: [
        Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: EzzyColors.navy)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 12, color: EzzyColors.grey500)),
      ]);

  Widget _wallet(BuildContext context, DriverStats s) => FleetWalletCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('COD in hand',
                style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
            if (s.pendingCodCount > 0) FleetBadge('${s.pendingCodCount} to settle', tone: FleetTone.warning),
          ]),
          const SizedBox(height: 6),
          Text(qar(s.codInHand),
              style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            _heroStat('Available credit', amount2(s.availableCredit)),
            _heroStat('Pending earnings', amount2(s.pendingEarnings)),
          ]),
        ]),
      );

  Widget _heroStat(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11)),
      ]);
}
