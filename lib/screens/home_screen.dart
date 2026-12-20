import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/transaction.dart';
import '../state/home_provider.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';

/// Home tab body: greeting, wallet hero, today stats, weekly performance and
/// a recent-activity list (from recent transactions). Ported from the PWA
/// dashboard, native-adapted.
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
      if (p.stats == null && !p.isLoading) p.load();
    });
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good Morning';
    if (h < 18) return 'Good Afternoon';
    return 'Good Evening';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<HomeProvider>();
    if (p.isLoading && p.stats == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (p.error != null && p.stats == null) {
      return _ErrorRetry(message: p.error!, onRetry: p.load);
    }
    final s = p.stats;
    return RefreshIndicator(
      onRefresh: p.load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Greeting
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_greeting, style: const TextStyle(color: EzzyColors.grey500, fontSize: 13)),
                    const SizedBox(height: 2),
                    Text(
                      (s?.driverName.isNotEmpty ?? false) ? s!.driverName : 'Driver',
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: EzzyColors.navy),
                    ),
                  ],
                ),
              ),
              const CircleAvatar(
                radius: 24, backgroundColor: EzzyColors.navy,
                child: Icon(Icons.person, color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Wallet hero (dual)
          FleetWalletCard(
            child: Row(
              children: [
                _WalletHalf(label: 'COD In-Hand', value: s?.codInHand ?? '0'),
                Container(width: 1, height: 44, color: Colors.white24),
                _WalletHalf(label: 'Wallet Available', value: s?.availableCredit ?? '0'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Today stats
          Row(
            children: [
              Expanded(
                  child: FleetStatTile(
                      icon: Icons.local_shipping, tone: FleetTone.success,
                      value: '${s?.todayTotal ?? 0}', label: "Today's Deliveries")),
              const SizedBox(width: 12),
              Expanded(
                  child: FleetStatTile(
                      icon: Icons.schedule, tone: FleetTone.warning,
                      value: '${s?.todayPending ?? 0}', label: 'Pending')),
              const SizedBox(width: 12),
              Expanded(
                  child: FleetStatTile(
                      icon: Icons.payments, tone: FleetTone.danger,
                      value: s?.codInHand ?? '0', label: 'COD (QR)')),
            ],
          ),
          const SizedBox(height: 16),
          // This week
          FleetCard(
            title: 'This Week',
            icon: Icons.insights,
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                        child: FleetStatTile(
                            icon: Icons.inventory_2, tone: FleetTone.info,
                            value: '${s?.totalDeliveries ?? 0}', label: 'Deliveries')),
                    const SizedBox(width: 12),
                    Expanded(
                        child: FleetStatTile(
                            icon: Icons.check_circle, tone: FleetTone.success,
                            value: '${(s?.successRate ?? 0).toStringAsFixed(0)}%', label: 'Success')),
                    const SizedBox(width: 12),
                    Expanded(
                        child: FleetStatTile(
                            icon: Icons.star, tone: FleetTone.warning,
                            value: (s?.customerRating ?? 0).toStringAsFixed(1), label: 'Rating')),
                  ],
                ),
                const SizedBox(height: 16),
                _WeeklyGoal(delivered: s?.totalDeliveries ?? 0, goal: 100),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Recent activity
          FleetCard(
            title: 'Recent Activity',
            icon: Icons.history,
            child: p.recent.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('No recent activity yet.', style: TextStyle(color: EzzyColors.grey500)),
                  )
                : Column(children: [for (final t in p.recent) _ActivityRow(t)]),
          ),
        ],
      ),
    );
  }
}

class _WalletHalf extends StatelessWidget {
  const _WalletHalf({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            const SizedBox(height: 6),
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text(value, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(width: 4),
              const Text('QR', style: TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ],
        ),
      );
}

class _WeeklyGoal extends StatelessWidget {
  const _WeeklyGoal({required this.delivered, required this.goal});
  final int delivered;
  final int goal;
  @override
  Widget build(BuildContext context) {
    final pct = (delivered / goal).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('Weekly Goal', style: TextStyle(fontSize: 12, color: EzzyColors.grey500)),
          Text('$delivered/$goal', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(EzzyColors.radiusFull),
          child: LinearProgressIndicator(
            value: pct, minHeight: 8,
            backgroundColor: EzzyColors.grey100, color: EzzyColors.success,
          ),
        ),
      ],
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow(this.t);
  final Transaction t;
  @override
  Widget build(BuildContext context) {
    final isCredit = !t.amount.startsWith('-');
    return FleetListItem(
      icon: t.type == 'bonus' ? Icons.card_giftcard : Icons.payments,
      tone: isCredit ? FleetTone.success : FleetTone.danger,
      title: t.typeDisplay.isNotEmpty ? t.typeDisplay : t.type,
      subtitle: t.taskNumber != null ? '#${t.taskNumber}' : t.description,
      trailing: Text('${isCredit ? '+' : ''}${t.amount} QR',
          style: TextStyle(
              fontWeight: FontWeight.w700, color: isCredit ? EzzyColors.success : EzzyColors.danger)),
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  const _ErrorRetry({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(message, style: const TextStyle(color: EzzyColors.danger)),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ]),
      );
}
