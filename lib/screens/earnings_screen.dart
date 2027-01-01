import 'package:material_ui/material_ui.dart';
import '../widgets/motion.dart';
import '../widgets/skeleton.dart';
import 'package:provider/provider.dart';
import '../models/settlement.dart';
import '../models/transaction.dart';
import '../state/earnings_provider.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/fmt.dart';
import 'transaction_detail_screen.dart';
import 'settlement_detail_screen.dart';

/// Earnings page (pushed from Profile): wallet summary, period filter,
/// breakdown, transactions and settlements. Native port of the PWA earnings.
class EarningsScreen extends StatefulWidget {
  const EarningsScreen({super.key});
  @override
  State<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends State<EarningsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = context.read<EarningsProvider>();
      if (p.stats == null && !p.isLoading) p.load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<EarningsProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Earnings')),
      body: p.stats == null
          ? (p.error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(p.error!, style: const TextStyle(color: EzzyColors.danger)),
                    TextButton(onPressed: p.load, child: const Text('Retry')),
                  ]),
                )
              : const SkeletonPage())
          : RefreshIndicator(
                  onRefresh: p.load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _wallet(p),
                      const SizedBox(height: 16),
                      _periodTabs(p),
                      const SizedBox(height: 16),
                      _breakdown(p),
                      const SizedBox(height: 16),
                      _transactions(p.transactions),
                      const SizedBox(height: 16),
                      _settlements(p.settlements),
                    ],
                  ),
                ),
    );
  }

  Widget _wallet(EarningsProvider p) {
    final s = p.stats!;
    return FleetWalletCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Total Earnings', style: TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(amount2(s.totalLifetimeEarnings),
                style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
            const SizedBox(width: 6),
            const Text('QAR', style: TextStyle(color: Colors.white70)),
          ]),
          const SizedBox(height: 16),
          Row(
            children: [
              _wStat('COD In-Hand', '${amount2(s.codInHand)} QAR'),
              _wStat('Pending', '${amount2(s.pendingEarnings)} QAR'),
              _wStat('Available', '${amount2(s.availableCredit)} QAR'),
            ],
          ),
          if (s.isWalletWarning || s.isWalletBlocked) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
              child: Row(children: [
                const Icon(Icons.warning_amber_rounded, color: EzzyColors.gold, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.isWalletBlocked
                        ? 'Wallet limit reached — settle COD to continue.'
                        : 'Approaching your wallet limit (${s.walletUsagePct.toStringAsFixed(0)}%).',
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                  ),
                ),
              ]),
            ),
          ],
        ],
      ),
    );
  }

  Widget _wStat(String label, String value) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11)),
        ]),
      );

  Widget _periodTabs(EarningsProvider p) => SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'week', label: Text('Week')),
          ButtonSegment(value: 'month', label: Text('Month')),
          ButtonSegment(value: 'all', label: Text('All')),
        ],
        selected: {p.period},
        showSelectedIcon: false,
        onSelectionChanged: (s) => p.setPeriod(s.first),
      );

  Widget _breakdown(EarningsProvider p) {
    final s = p.stats!;
    return Row(
      children: [
        Expanded(
            child: FleetStatTile(
                icon: Icons.local_shipping, tone: FleetTone.info,
                value: '${s.finishedDeliveries}', label: 'Deliveries')),
        const SizedBox(width: 12),
        Expanded(
            child: FleetStatTile(
                icon: Icons.payments, tone: FleetTone.success,
                value: amount2(s.earningsThisPeriod), label: 'This Period (QAR)')),
        const SizedBox(width: 12),
        Expanded(
            child: FleetStatTile(
                icon: Icons.account_balance_wallet, tone: FleetTone.warning,
                value: amount2(s.pendingSettlementAmount), label: 'To Settle (QAR)')),
      ],
    );
  }

  Widget _transactions(List<Transaction> txns) => FleetCard(
        title: 'Transactions',
        icon: Icons.receipt_long,
        child: txns.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('No transactions yet.', style: TextStyle(color: context.ez.textMuted)))
            : Column(children: [
                for (final t in txns)
                  FleetListItem(
                    icon: t.type == 'bonus' ? Icons.card_giftcard : Icons.payments,
                    tone: t.isCustomerCash
                        ? FleetTone.neutral
                        : t.isOut
                            ? FleetTone.danger
                            : FleetTone.success,
                    title: t.typeDisplay.isNotEmpty ? t.typeDisplay : t.type,
                    subtitle: t.taskNumber != null ? '#${t.taskNumber}' : t.description,
                    onTap: () => Navigator.of(context).push(EzzyPageRoute(
                        builder: (_) => TransactionDetailScreen(code: t.code))),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('${t.isOut ? '-' : '+'}${amount2(t.signedAmount.replaceFirst(RegExp('^[+-]'), ''))} QAR',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: t.isCustomerCash
                                  ? context.ez.textStrong
                                  : t.isOut
                                      ? EzzyColors.danger
                                      : EzzyColors.success)),
                      Icon(Icons.chevron_right, color: context.ez.textFaint),
                    ]),
                  ),
              ]),
      );

  Widget _settlements(List<Settlement> settlements) => FleetCard(
        title: 'Settlements',
        icon: Icons.account_balance,
        child: settlements.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('No settlements yet.', style: TextStyle(color: context.ez.textMuted)))
            : Column(children: [
                for (final s in settlements)
                  FleetListItem(
                    icon: Icons.account_balance,
                    tone: s.status == 'paid' ? FleetTone.success : FleetTone.warning,
                    title: '${amount2(s.netAmount)} QAR',
                    subtitle: '${s.statusDisplay} · ${s.totalDeliveries} deliveries',
                    onTap: () => Navigator.of(context).push(EzzyPageRoute(
                        builder: (_) => SettlementDetailScreen(code: s.code))),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      FleetBadge(s.statusDisplay,
                          tone: s.status == 'paid' ? FleetTone.success : FleetTone.warning),
                      Icon(Icons.chevron_right, color: context.ez.textFaint),
                    ]),
                  ),
              ]),
      );
}
