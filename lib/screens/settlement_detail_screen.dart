import 'package:material_ui/material_ui.dart';
import '../widgets/skeleton.dart';
import 'package:provider/provider.dart';
import '../models/settlement.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/fmt.dart';

/// Full detail for one settlement, fetched on demand by [code]: breakdown,
/// dates and the nested transactions.
class SettlementDetailScreen extends StatefulWidget {
  const SettlementDetailScreen({super.key, required this.code});
  final String code;
  @override
  State<SettlementDetailScreen> createState() => _SettlementDetailScreenState();
}

class _SettlementDetailScreenState extends State<SettlementDetailScreen> {
  late Future<Settlement> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<ApiService>().getSettlement(widget.code);
  }

  void _reload() => setState(() {
        _future = context.read<ApiService>().getSettlement(widget.code);
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settlement')),
      body: FutureBuilder<Settlement>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const SkeletonPage(cards: 2);
          }
          if (snap.hasError) {
            return FleetEmpty(
              icon: Icons.error_outline,
              title: 'Could not load',
              text: snap.error is ApiException ? (snap.error as ApiException).userMessage : null,
              action: FilledButton(onPressed: _reload, child: const Text('Retry')),
            );
          }
          final s = snap.data!;
          final paid = s.status == 'paid';
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              FleetWalletCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: FleetBadge(s.statusDisplay,
                          tone: paid ? FleetTone.success : FleetTone.warning),
                    ),
                    const Text('Net amount', style: TextStyle(color: Colors.white70, fontSize: 13)),
                    const SizedBox(height: 6),
                    Text('${amount2(s.netAmount)} QAR',
                        style: const TextStyle(
                            color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('${s.totalDeliveries} deliveries · ${s.code}',
                        style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FleetCard(
                title: 'Breakdown',
                icon: Icons.summarize,
                child: Column(
                  children: [
                    _row('Gross earnings', '${amount2(s.grossEarnings)} QAR'),
                    if (s.totalDeliveryCharges != null)
                      _row('Delivery charges', '${amount2(s.totalDeliveryCharges!)} QAR'),
                    _row('Bonuses', '+${amount2(s.bonuses)} QAR'),
                    _row('Deductions', '-${amount2(s.deductions)} QAR'),
                    const Divider(height: 18),
                    _row('Net', '${amount2(s.netAmount)} QAR', strong: true),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FleetCard(
                title: 'Period & payment',
                icon: Icons.event,
                child: Column(
                  children: [
                    if (s.periodStart != null || s.periodEnd != null)
                      _row('Period', '${shortDate(s.periodStart)} – ${shortDate(s.periodEnd)}'),
                    if (s.paymentMethod.isNotEmpty) _row('Method', s.paymentMethod),
                    if (s.paymentReference.isNotEmpty) _row('Reference', s.paymentReference),
                    if (s.approvedAt != null) _row('Approved', shortDate(s.approvedAt)),
                    if (s.paidAt != null) _row('Paid', shortDate(s.paidAt)),
                    if (s.notes != null && s.notes!.isNotEmpty) _row('Notes', s.notes!),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FleetCard(
                title: 'Transactions',
                icon: Icons.receipt_long,
                child: s.transactions.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text('No transactions in this settlement.',
                            style: TextStyle(color: context.ez.textMuted)))
                    : Column(children: [
                        for (final t in s.transactions)
                          FleetListItem(
                            icon: t.type == 'bonus' ? Icons.card_giftcard : Icons.payments,
                            tone: t.isCustomerCash
                                ? FleetTone.neutral
                                : t.isOut
                                    ? FleetTone.danger
                                    : FleetTone.success,
                            title: t.typeDisplay.isNotEmpty ? t.typeDisplay : t.type,
                            subtitle: [t.code, t.description].where((e) => e.isNotEmpty).join(' · '),
                            trailing: Text('${t.isOut ? '-' : '+'}${amount2(t.signedAmount.replaceFirst(RegExp('^[+-]'), ''))} QAR',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: t.isCustomerCash
                                        ? context.ez.textStrong
                                        : t.isOut
                                            ? EzzyColors.danger
                                            : EzzyColors.success)),
                          ),
                      ]),
              ),
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }

  Widget _row(String label, String value, {bool strong = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: Text(label,
                  style: TextStyle(
                      color: strong ? context.ez.textStrong : context.ez.textMuted,
                      fontSize: 13.5,
                      fontWeight: strong ? FontWeight.w700 : FontWeight.w400)),
            ),
            const SizedBox(width: 12),
            // A long note or reference wraps instead of running off the screen.
            Expanded(
              flex: 3,
              child: Text(value,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                      color: context.ez.textStrong,
                      fontSize: 13.5,
                      fontWeight: strong ? FontWeight.w800 : FontWeight.w600)),
            ),
          ],
        ),
      );
}
