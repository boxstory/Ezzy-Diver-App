import 'package:flutter/material.dart';
import '../widgets/motion.dart';
import 'package:provider/provider.dart';
import '../models/driver_stats.dart';
import '../state/home_provider.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/fmt.dart';
import '../widgets/notification_bell.dart';
import '../widgets/skeleton.dart';
import 'earnings_screen.dart';
import 'hub_batches_screen.dart';

/// Home tab: greeting, wallet hero, today's deliveries, this-week performance
/// and a short recent-activity list. Mirrors the PWA home dashboard.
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
      body: RefreshIndicator(
        onRefresh: () {
          Haptics.light();
          return p.load();
        },
        child: _body(p),
      ),
    );
  }

  Widget _body(HomeProvider p) {
    if (p.isLoading && p.stats == null) {
      return const SkeletonPage(cards: 3);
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
    return FadeInUp(
      child: SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
        Text('Hello${s.driverName.isNotEmpty ? ', ${s.driverName}' : ''}',
            style: Theme.of(context).textTheme.headlineMedium!.copyWith(color: context.ez.textStrong)),
        const SizedBox(height: 4),
        Text("Here's your day at a glance.", style: TextStyle(color: context.ez.textMuted)),
        const SizedBox(height: 16),
        _wallet(s),
        const SizedBox(height: 16),
        FleetCard(
          title: "Today's Deliveries",
          icon: Icons.local_shipping,
          child: Row(children: [
            Expanded(child: FleetStatTile(
                icon: Icons.inventory_2, tone: FleetTone.info, value: '${s.todayTotal}', label: 'Total')),
            Expanded(child: FleetStatTile(
                icon: Icons.check_circle, tone: FleetTone.success, value: '${s.todayCompleted}', label: 'Done')),
            Expanded(child: FleetStatTile(
                icon: Icons.directions_run, tone: FleetTone.warning, value: '${s.todayInProgress}', label: 'Active')),
            Expanded(child: FleetStatTile(
                icon: Icons.pending_actions, tone: FleetTone.neutral, value: '${s.todayPending}', label: 'Pending')),
          ]),
        ),
        const SizedBox(height: 16),
        FleetCard(
          title: 'This Week',
          icon: Icons.insights,
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            _mini('${s.totalDeliveries}', 'Deliveries'),
            _mini('${s.successRate.toStringAsFixed(0)}%', 'Success'),
            _mini(rating5(s.customerRating).toStringAsFixed(1), 'Rating', icon: Icons.star),
          ]),
        ),
        const SizedBox(height: 16),
        InkWell(
          borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
          onTap: () => Navigator.of(context).push(
              EzzyPageRoute(builder: (_) => const HubBatchesScreen())),
          child: FleetCard(
            child: Row(children: [
              const FleetIconChip(Icons.warehouse, tone: FleetTone.info),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Hub pickups',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: context.ez.textStrong)),
                  const SizedBox(height: 2),
                  Text('Collect and deliver batched orders from the hub.',
                      style: TextStyle(color: context.ez.textMuted, fontSize: 12.5)),
                ]),
              ),
              Icon(Icons.chevron_right, color: context.ez.textFaint),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        FleetCard(
          title: 'Recent Activity',
          icon: Icons.history,
          action: TextButton(
            onPressed: () => Navigator.of(context).push(
                EzzyPageRoute(builder: (_) => const EarningsScreen())),
            child: const Text('Earnings'),
          ),
          child: p.recent.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('No recent activity.', style: TextStyle(color: context.ez.textMuted)))
              : Column(children: [
                  for (final t in p.recent)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(t.typeDisplay,
                                style: TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 13.5, color: context.ez.textStrong)),
                            Text(dateTimeShort(t.createdAt),
                                style: TextStyle(fontSize: 11, color: context.ez.textFaint)),
                          ]),
                        ),
                        Text('${t.amount.trim().startsWith('-') ? '' : '+'}${amount2(t.amount)} QAR',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: t.amount.trim().startsWith('-') ? EzzyColors.danger : EzzyColors.success)),
                      ]),
                    ),
                ]),
        ),
        const SizedBox(height: 24),
        ],
      ),
    ),
    );
  }

  Widget _mini(String value, String label, {IconData? icon}) {
    final valueStyle = TextStyle(
        fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: context.ez.textStrong);
    return MergeSemantics(
      child: Column(children: [
        if (icon != null)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 18, color: EzzyColors.gold),
            const SizedBox(width: 4),
            Text(value, style: valueStyle),
          ])
        else
          Text(value, style: valueStyle),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: context.ez.textMuted)),
      ]),
    );
  }

  Widget _wallet(DriverStats s) => FleetWalletCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (s.pendingCodCount > 0)
            Align(
              alignment: Alignment.centerRight,
              child: FleetBadge('${s.pendingCodCount} to settle', tone: FleetTone.warning),
            ),
          Row(children: [
            Expanded(child: _heroStat('COD In-Hand', s.codInHand)),
            Expanded(child: _heroStat('Wallet Available', s.availableCredit)),
          ]),
          const SizedBox(height: 14),
          _heroStat('Pending Earnings', s.pendingEarnings),
        ]),
      );

  Widget _heroStat(String label, String amount) => MergeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
          const SizedBox(height: 4),
          CountUp(
            double.tryParse(amount.trim()) ?? 0,
            builder: (_, v) => MoneyText(v.toStringAsFixed(2),
                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
          ),
        ]),
      );
}
