import 'package:flutter/material.dart';
import '../widgets/skeleton.dart';
import 'package:provider/provider.dart';
import '../models/transaction.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/fmt.dart';

/// Full detail for one wallet transaction, fetched on demand by [code].
class TransactionDetailScreen extends StatefulWidget {
  const TransactionDetailScreen({super.key, required this.code});
  final String code;
  @override
  State<TransactionDetailScreen> createState() => _TransactionDetailScreenState();
}

class _TransactionDetailScreenState extends State<TransactionDetailScreen> {
  late Future<Transaction> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<ApiService>().getTransaction(widget.code);
  }

  void _reload() => setState(() {
        _future = context.read<ApiService>().getTransaction(widget.code);
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Transaction')),
      body: FutureBuilder<Transaction>(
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
          final t = snap.data!;
          final isDebit = t.isOut;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              FleetWalletCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.typeDisplay.isNotEmpty ? t.typeDisplay : t.type,
                        style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    const SizedBox(height: 6),
                    Text('${isDebit ? '-' : '+'}${amount2(t.signedAmount.replaceFirst(RegExp('^[+-]'), ''))} QAR',
                        style: TextStyle(
                            color: isDebit ? EzzyColors.gold : Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w800)),
                    if (t.createdAt != null) ...[
                      const SizedBox(height: 6),
                      Text(dateTimeShort(t.createdAt),
                          style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FleetCard(
                title: 'Details',
                icon: Icons.receipt_long,
                child: Column(
                  children: [
                    _row('Code', t.code),
                    if (t.description.isNotEmpty) _row('Description', t.description),
                    if (t.paymentMethod.isNotEmpty) _row('Payment method', t.paymentMethod),
                    if (t.referenceNumber.isNotEmpty) _row('Reference', t.referenceNumber),
                    if (t.taskNumber != null) _row('Task', '#${t.taskNumber}'),
                    if (t.settlementCode != null) _row('Settlement', t.settlementCode!),
                    if (t.notes != null && t.notes!.isNotEmpty) _row('Notes', t.notes!),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FleetCard(
                title: 'Running balances',
                icon: Icons.account_balance_wallet,
                child: Column(
                  children: [
                    _row('COD in-hand', '${amount2(t.codInHandAfter)} QAR'),
                    _row('Wallet balance', '${amount2(t.walletBalanceAfter)} QAR'),
                    _row('Pending earnings', '${amount2(t.pendingEarningsAfter)} QAR'),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 130,
              child: Text(label, style: const TextStyle(color: EzzyColors.grey500, fontSize: 13)),
            ),
            Expanded(
              child: Text(value,
                  style: const TextStyle(
                      color: EzzyColors.grey900, fontSize: 13.5, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
}
