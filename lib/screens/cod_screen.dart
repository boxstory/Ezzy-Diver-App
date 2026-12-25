import 'package:flutter/material.dart';
import '../widgets/motion.dart';
import 'package:provider/provider.dart';
import '../config/settle_methods.dart';
import '../models/driver_work.dart';
import '../models/order.dart';
import '../state/home_provider.dart';
import '../state/orders_provider.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/fmt.dart';
import '../widgets/notification_bell.dart';
import '../widgets/task_detail_sheet.dart';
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

  Future<void> _settle() async {
    final home = context.read<HomeProvider>();
    await Navigator.of(context).push(EzzyPageRoute(builder: (_) => const CodReconcileScreen()));
    if (mounted) home.load();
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
    // The server says which cash is still with the driver; without it (an older
    // server) every COD delivered lately is listed.
    final handin = home.cash?.handin;
    // A finished order has no COD of its own any more: go by the server's list.
    bool stillHeld(Order o) => handin == null || (o.pendingSync && _isCod(o))
        ? _isCod(o)
        : handin.containsKey(o.info?.taskId);
    String held(Order o) => handin?[o.info?.taskId] ?? _codStr(o);
    final collected = orders.completed
        .where((o) => o.status == OrderStatus.delivered && stillHeld(o))
        .toList();
    final collectedSum = sumMoney(collected.map(held));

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
                        onPressed: _settle,
                        icon: const Icon(Icons.account_balance),
                        label: const Text('Settle COD'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (home.cash != null) ...[
                _CashByMethod(home.cash!),
                const SizedBox(height: 16),
              ],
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
                            title: o.recipientName.isEmpty ? o.displayNumber : o.recipientName,
                            subtitle: [o.displayNumber, o.address].where((s) => s.isNotEmpty).toSet().join(' · '),
                            onTap: () => showTaskDetail(context, o),
                            trailing: Text(qar(_codStr(o)),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, color: EzzyColors.warning)),
                          ),
                      ]),
              ),
              const SizedBox(height: 16),
              FleetCard(
                title: handin == null ? 'Collected — last 30 days' : 'Collected — pending settlement',
                icon: Icons.check_circle,
                child: collected.isEmpty
                    ? const _EmptyRow('No cash to hand in.')
                    : Column(children: [
                        for (final o in collected)
                          FleetListItem(
                            icon: Icons.payments,
                            tone: FleetTone.success,
                            title: o.recipientName.isEmpty ? o.displayNumber : o.recipientName,
                            subtitle: '${o.displayNumber} · ${dateTimeShort(o.completedAt)}',
                            trailing: Text('+${qar(held(o))}',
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

/// Collections since the last hand-in, by method, as on the PWA's Cash page.
class _CashByMethod extends StatelessWidget {
  const _CashByMethod(this.cash);
  final CashSummary cash;

  @override
  Widget build(BuildContext context) => FleetCard(
        title: 'Collected by method',
        icon: Icons.pie_chart_outline,
        child: Column(children: [
          _row(context, 'Cash', cash.cash),
          _row(context, 'Fawran', cash.fawran),
          _row(context, 'Card', cash.card),
          // Off for now, but counted in the total when there is some.
          if (sumMoney([cash.link.amount]) != '0.00') _row(context, kMethodNames['link']!, cash.link),
          _row(context, 'Prepaid', cash.prepaid),
          const Divider(height: 16),
          Row(children: [
            const Expanded(child: Text('Total', style: TextStyle(fontWeight: FontWeight.w700))),
            Text('${amount2(cash.total)} QAR', style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
        ]),
      );

  Widget _row(BuildContext context, String label, CashLine line) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(label)),
          Text(line.orders == 1 ? '1 order' : '${line.orders} orders',
              style: TextStyle(color: context.ez.textMuted, fontSize: 12.5)),
          const SizedBox(width: 12),
          Text('${amount2(line.amount)} QAR'),
        ]),
      );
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
