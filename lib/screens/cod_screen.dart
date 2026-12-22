import 'package:flutter/material.dart';
import '../widgets/motion.dart';
import 'package:provider/provider.dart';
import '../models/order.dart';
import '../state/home_provider.dart';
import '../state/orders_provider.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/fmt.dart';
import '../widgets/notification_bell.dart';
import 'cod_reconcile_screen.dart';
import 'earnings_screen.dart';

/// COD (cash-on-delivery) reconciliation tab. Mirrors the PWA COD page:
/// shows the cash the driver is holding, COD still to collect on active
/// orders, and COD already collected that is pending settlement. Data is
/// composed from the live orders feed plus the dashboard COD totals — no
/// separate endpoint, so it works in both live and mock modes.
class CodScreen extends StatefulWidget {
  const CodScreen({super.key});
  @override
  State<CodScreen> createState() => _CodScreenState();
}

class _CodScreenState extends State<CodScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final home = context.read<HomeProvider>();
      if (home.stats == null && !home.isLoading) home.load();
      final orders = context.read<OrdersProvider>();
      if (orders.orders.isEmpty && !orders.isLoading) orders.fetch();
    });
  }

  bool _isCod(Order o) => o.collect != null || (o.codAmount ?? 0) > 0;

  /// The authoritative amount string for an order: the decimal `collect` when
  /// present, else the legacy integer COD.
  String _codStr(Order o) => o.collect?.amount ?? '${o.codAmount ?? 0}';

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeProvider>();
    final orders = context.watch<OrdersProvider>();

    final toCollect = orders.assigned.where(_isCod).toList();
    final collected =
        orders.completed.where((o) => o.status == OrderStatus.delivered && _isCod(o)).toList();
    final collectedSum = sumMoney(collected.map(_codStr));

    // Prefer the backend's authoritative in-hand figure; fall back to the sum
    // of recently collected COD (lossless, in minor units) when the dashboard
    // hasn't loaded.
    final inHand = home.stats?.codInHand ?? collectedSum;
    final toSettle = home.stats?.pendingCodCount ?? collected.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('COD'),
        actions: const [NotificationBell(), SizedBox(width: 4)],
      ),
      body: RefreshIndicator(
        onRefresh: () => Future.wait([home.load(), orders.fetch()]),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FleetWalletCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (toSettle > 0)
                      Align(
                        alignment: Alignment.centerRight,
                        child: FleetBadge('$toSettle to settle', tone: FleetTone.warning),
                      ),
                    const Text('COD In-Hand',
                        style: TextStyle(color: Colors.white60, fontSize: 12)),
                    const SizedBox(height: 4),
                    Text('${amount2(inHand)} QAR',
                        style: const TextStyle(
                            color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    const Text('Cash collected and not yet settled with the office.',
                        style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: Colors.white, foregroundColor: EzzyColors.navy),
                        onPressed: () => Navigator.of(context).push(
                            EzzyPageRoute(builder: (_) => const CodReconcileScreen())),
                        icon: const Icon(Icons.account_balance),
                        label: const Text('Settle COD'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FleetCard(
                title: 'How settlement works',
                icon: Icons.info_outline,
                action: TextButton(
                  onPressed: () => Navigator.of(context).push(
                      EzzyPageRoute(builder: (_) => const EarningsScreen())),
                  child: const Text('Earnings'),
                ),
                child: const Text(
                  'Hand the cash you are holding to the office. Settled amounts move '
                  'into your wallet and appear in Earnings.',
                  style: TextStyle(color: EzzyColors.grey600, fontSize: 13.5),
                ),
              ),
              const SizedBox(height: 16),
              FleetCard(
                title: 'To collect',
                icon: Icons.local_atm,
                child: toCollect.isEmpty
                    ? const _EmptyRow('No COD on your active orders.')
                    : Column(children: [
                        for (final o in toCollect)
                          FleetListItem(
                            icon: Icons.local_shipping,
                            tone: FleetTone.warning,
                            title: o.recipientName.isEmpty ? o.id : o.recipientName,
                            subtitle: o.address,
                            trailing: Text(qar(_codStr(o)),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, color: EzzyColors.warning)),
                          ),
                      ]),
              ),
              const SizedBox(height: 16),
              FleetCard(
                title: 'Collected — pending settlement',
                icon: Icons.check_circle,
                child: collected.isEmpty
                    ? const _EmptyRow('Nothing collected yet.')
                    : Column(children: [
                        for (final o in collected)
                          FleetListItem(
                            icon: Icons.payments,
                            tone: FleetTone.success,
                            title: o.recipientName.isEmpty ? o.id : o.recipientName,
                            subtitle: dateTimeShort(o.completedAt),
                            trailing: Text('+${qar(_codStr(o))}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, color: EzzyColors.success)),
                          ),
                      ]),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyRow extends StatelessWidget {
  const _EmptyRow(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(text, style: const TextStyle(color: EzzyColors.grey500)),
      );
}
