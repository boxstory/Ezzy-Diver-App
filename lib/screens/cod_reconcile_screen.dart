import 'package:flutter/material.dart';
import '../widgets/skeleton.dart';
import 'package:provider/provider.dart';
import '../services/api_service.dart';
import '../state/cod_reconcile_provider.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/fmt.dart';

/// Reconcile collected COD with the office: pick the tasks whose cash you are
/// handing over, choose a payment method, and submit (single or bulk).
class CodReconcileScreen extends StatelessWidget {
  const CodReconcileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (ctx) => CodReconcileProvider(ctx.read<ApiService>())..load(),
      child: const _CodReconcileView(),
    );
  }
}

/// Payment methods valid for a single submit; `pos` is dropped for bulk.
const _methodsSingle = ['cash', 'pos', 'fawran', 'bank', 'atm'];
const _methodsBulk = ['cash', 'fawran', 'bank', 'atm'];
const _methodNames = {
  'cash': 'Cash',
  'pos': 'Card / POS',
  'fawran': 'Fawran',
  'bank': 'Bank transfer',
  'atm': 'ATM deposit',
};

class _CodReconcileView extends StatefulWidget {
  const _CodReconcileView();
  @override
  State<_CodReconcileView> createState() => _CodReconcileViewState();
}

class _CodReconcileViewState extends State<_CodReconcileView> {
  String _method = 'cash';

  List<String> get _methods =>
      context.read<CodReconcileProvider>().selected.length > 1 ? _methodsBulk : _methodsSingle;

  /// Keeps the selected payment method valid for the current selection size,
  /// so the chip row never shows nothing (or submits silently under cash).
  void _onSelectionChanged(void Function() change) {
    change();
    if (!_methods.contains(_method)) setState(() => _method = 'cash');
  }

  Future<void> _submit() async {
    final p = context.read<CodReconcileProvider>();
    // A method invalid for the current selection size falls back to cash.
    final method = _methods.contains(_method) ? _method : 'cash';
    final n = p.selected.length;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hand in ${qar(p.selectedAmount)}?'),
        content: Text('$n order${n == 1 ? '' : 's'} \u00b7 ${_methodNames[method]}\n\n'
            'Submit only what you have really given to the office. They check the amount before it is settled.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not yet')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yes, submit')),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final ok = await p.submitSelected(paymentMethod: method);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (ok) {
      final r = p.lastResult;
      messenger.showSnackBar(SnackBar(
        content: Text(r == null
            ? 'COD submitted'
            : 'Submitted ${qar(p.submittedAmount)} · ${r.tasksSettled} order(s). Waiting for the office to check it.'),
      ));
    } else {
      messenger.showSnackBar(SnackBar(content: Text(p.error ?? 'Could not submit COD.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<CodReconcileProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Settle COD')),
      // Pinned: the button and the amount stay in view however long the list is.
      bottomNavigationBar: p.tasks.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  onPressed: (p.selected.isEmpty || p.isSubmitting) ? null : _submit,
                  icon: p.isSubmitting
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send),
                  label: Text(p.selected.isEmpty
                      ? 'Select orders to submit'
                      : 'Submit ${qar(p.selectedAmount)}'),
                ),
              ),
            ),
      body: p.isLoading && p.tasks.isEmpty
          ? const SkeletonPage()
          : p.error != null && p.tasks.isEmpty
              ? FleetEmpty(
                  icon: Icons.error_outline,
                  title: 'Could not load',
                  text: p.error,
                  action: FilledButton(onPressed: p.load, child: const Text('Retry')),
                )
              : p.tasks.isEmpty
                  ? const FleetEmpty(
                      icon: Icons.verified,
                      title: 'All COD settled',
                      text: 'You have no collected cash pending settlement.',
                    )
                  : RefreshIndicator(
                      onRefresh: p.load,
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          FleetWalletCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Pending COD',
                                    style: TextStyle(color: Colors.white60, fontSize: 12)),
                                const SizedBox(height: 4),
                                Text('${amount2(p.pending?.totalPendingCod ?? '0')} QAR',
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                    '${p.selected.length} of ${p.tasks.length} selected · ${qar(p.selectedAmount)}',
                                    style: TextStyle(color: context.ez.textMuted, fontSize: 13)),
                              ),
                              TextButton(
                                onPressed: () => _onSelectionChanged(
                                    p.selected.length == p.tasks.length ? p.clearSelection : p.selectAll),
                                child: Text(
                                    p.selected.length == p.tasks.length ? 'Clear' : 'Select all'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          FleetCard(
                            title: 'Orders with cash to hand in',
                            icon: Icons.local_atm,
                            child: Material(
                              type: MaterialType.transparency,
                              child: Column(
                              children: [
                                for (final t in p.tasks)
                                  CheckboxListTile(
                                    contentPadding: EdgeInsets.zero,
                                    dense: true,
                                    controlAffinity: ListTileControlAffinity.leading,
                                    value: p.selected.contains(t.taskId),
                                    onChanged: (_) => _onSelectionChanged(() => p.toggle(t.taskId)),
                                    title: Text(t.customerName ?? t.taskNumber,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600, fontSize: 14)),
                                    subtitle: Text(
                                        [t.orderNumber ?? t.taskNumber, dateTimeShort(t.codCollectedAt)]
                                            .where((s) => s.isNotEmpty)
                                            .join(' · '),
                                        style: const TextStyle(fontSize: 12, color: EzzyColors.grey500)),
                                    secondary: Text('${amount2(t.codCollectedAmount)} QAR',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w700, color: context.ez.textStrong)),
                                  ),
                              ],
                            ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          FleetCard(
                            title: 'Payment method',
                            icon: Icons.account_balance_wallet,
                            child: Wrap(
                              spacing: 8,
                              children: [
                                for (final m in _methods)
                                  ChoiceChip(
                                    label: Text(_methodNames[m]!),
                                    selected: _method == m,
                                    onSelected: (_) => setState(() => _method = m),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
    );
  }
}
