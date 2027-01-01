import 'package:material_ui/material_ui.dart';
import '../widgets/skeleton.dart';
import 'package:provider/provider.dart';
import '../config/settle_methods.dart';
import '../models/cod_pending.dart';
import '../models/json_utils.dart';
import '../services/api_service.dart';
import '../state/cod_reconcile_provider.dart';
import '../theme.dart';
import '../widgets/cod_split_sheet.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/fmt.dart';
import '../widgets/share_slip_button.dart';

/// Reconcile collected COD with the office: pick the tasks whose cash you are
/// handing over, choose a payment method, and submit (single or bulk). Money the
/// customers paid electronically is listed too, but never handed in as cash.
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

String _methodName(String method) => kMethodNames[method] ?? method;

/// 'Fawran QAR 200.00'.
String _part(String method, String amount) => '${_methodName(method)} ${qar(amount)}';

class _CodReconcileView extends StatefulWidget {
  const _CodReconcileView();
  @override
  State<_CodReconcileView> createState() => _CodReconcileViewState();
}

class _CodReconcileViewState extends State<_CodReconcileView> {
  String _method = kEnabledSettleMethods.first;

  Future<bool> _ask(
          {required String title,
          required String text,
          required String yes,
          String no = 'Not yet'}) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(text)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(no)),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
          ],
        ),
      ) ??
      false;

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _submit() async {
    final p = context.read<CodReconcileProvider>();
    final n = p.selected.length;
    final owed = _owedToDriver(p.amountDue);
    final sure = await _ask(
      title: owed == null ? 'Hand in ${qar(p.amountDue)}?' : 'Submit this hand-in?',
      text: [
        '$n order${n == 1 ? '' : 's'} \u00b7 ${_methodName(_method)}',
        if (p.split case final split?)
          '${split.entries.map((e) => _part(e.key, e.value)).join(', ')}\n'
              'The office can see this change.',
        if (p.doorRefunds != '0.00') _refundsLine(p),
        if (owed != null) 'The office owes you ${qar(owed)}.',
        'Submit only what you have really given to the office. They check the amount before it is settled.',
      ].join('\n\n'),
      yes: 'Yes, submit',
    );
    if (!sure || !mounted) return;
    final ok = await p.submitSelected(paymentMethod: _method);
    if (!mounted) return;
    if (!ok) return _say(p.error ?? 'Could not submit COD.');
    final paidOut = _owedToDriver(p.submittedAmount);
    _say('${paidOut == null ? 'Submitted ${qar(p.submittedAmount)}' : 'Submitted. The office owes you ${qar(paidOut)}'}'
        ' \u00b7 ${p.lastResult?.tasksSettled ?? n} order(s). Waiting for the office to check it.');
  }

  Future<void> _confirm() async {
    final p = context.read<CodReconcileProvider>();
    final sure = await _ask(
      title: 'Confirm electronic payments?',
      text: 'No cash is handed in. This tells the office you checked the payments on this list.',
      yes: 'Yes, confirm',
    );
    if (!sure || !mounted) return;
    final ok = await p.confirmElectronic();
    if (!mounted) return;
    _say(ok
        ? 'Electronic payments confirmed. Waiting for the office to check them.'
        : p.error ?? 'Could not confirm the payments.');
  }

  Future<void> _editSplit(CodPendingTask t) async {
    final p = context.read<CodReconcileProvider>();
    final parts = await showCodSplitSheet(
      context,
      total: t.collectedTotal!,
      parts: {'cash': p.cashOf(t), for (final l in p.legsOf(t)) l.method: l.amount},
    );
    if (parts == null || !mounted) return;
    final problem = p.setSplit(parts);
    if (problem != null) _say(problem);
  }

  /// Before anything that drops a saved split: its electronic part would then be
  /// handed in as cash, so the driver is asked first. False keeps the split.
  Future<bool> _mayDropSplit() async {
    final p = context.read<CodReconcileProvider>();
    if (p.split == null) return true;
    final t = p.splitTask;
    final sure = await _ask(
      title: 'Remove the split?',
      text: 'This removes the split on order ${t?.orderNumber ?? t?.taskNumber ?? ''}. '
          'It goes back to how the payment was recorded.',
      yes: 'Remove split',
      no: 'Keep split',
    );
    return sure && mounted;
  }

  /// Makes a [change] to the ticked orders. Every change drops a saved split.
  Future<void> _changeSelection(void Function() change) async {
    if (await _mayDropSplit()) change();
  }

  /// The amount without its sign when the office has to pay the driver, else null.
  static String? _owedToDriver(String amount) =>
      amount.startsWith('-') ? amount.substring(1) : null;

  /// Negative refunds are ones the office cancelled after a hand-in took them off.
  static String _refundsLine(CodReconcileProvider p) => p.doorRefunds.startsWith('-')
      ? 'Plus door refunds cancelled by the office ${qar(p.doorRefunds.substring(1))}'
      : 'Less refunds you paid at the door ${qar(p.doorRefunds)}';

  /// What is still open while there is no order to submit, so only the office can
  /// clear it. The server refuses a confirmation until then.
  static String _openCash(CodReconcileProvider p, String start) {
    final refunds = p.doorRefunds;
    final why = refunds.startsWith('-')
        ? 'door refunds cancelled by the office (${qar(refunds.substring(1))}) are still open'
        : refunds != '0.00'
            ? 'refunds you paid at the door (${qar(refunds)}) are still open'
            : 'you still hold ${qar(p.cashInHand)} in cash';
    return '$start: $why. Contact the office.';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<CodReconcileProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Settle COD')),
      // Pinned: the button and the amount stay in view however long the list is.
      bottomNavigationBar: _bottomBar([
        if (p.lastTransactionCode case final code?)
          ShareSlipButton(
            key: ValueKey(code),
            load: () => context.read<ApiService>().getTransaction(code),
          ),
        if (p.tasks.isNotEmpty)
          _bottomButton(
            p,
            icon: Icons.send,
            label: p.selected.isEmpty
                ? 'Select orders to submit'
                : p.needsAllCash
                    ? 'Tick all cash orders first'
                    : _owedToDriver(p.amountDue) != null
                        ? 'Submit'
                        : 'Submit ${qar(p.amountDue)}',
            onPressed: p.selected.isEmpty || p.needsAllCash ? null : _submit,
          )
        else if (p.canConfirm)
          _bottomButton(
            p,
            icon: Icons.verified,
            label: 'Confirm electronic payments',
            onPressed: _confirm,
          ),
      ]),
      body: p.isLoading && p.tasks.isEmpty
          ? const SkeletonPage()
          : p.pending == null
              ? FleetEmpty(
                  icon: Icons.error_outline,
                  title: 'Could not load',
                  text: p.error,
                  action: FilledButton(onPressed: p.load, child: const Text('Retry')),
                )
              : p.tasks.isEmpty && !p.onlyElectronic
                  ? p.hasOpenCash
                      ? FleetEmpty(
                          icon: Icons.error_outline,
                          title: 'Not all settled',
                          text: _openCash(p, 'Not settled yet'),
                          action: FilledButton(onPressed: p.load, child: const Text('Refresh')),
                        )
                      : aboveZero(p.awaitingOffice)
                          ? FleetEmpty(
                              icon: Icons.hourglass_top,
                              title: 'Waiting for the office',
                              text: 'You have nothing left to hand in. The office still has to confirm '
                                  '${qar(p.awaitingOffice)} you submitted.',
                              action: FilledButton(onPressed: p.load, child: const Text('Refresh')),
                            )
                          : const FleetEmpty(
                              icon: Icons.verified,
                              title: 'All COD settled',
                              text: 'You have no collected cash pending settlement.',
                            )
                  : RefreshIndicator(
                      onRefresh: () async {
                        if (!p.isBusy && await _mayDropSplit()) await p.load();
                      },
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          if (p.tasks.isNotEmpty) ..._cashCards(p),
                          if (p.electronicItems.isNotEmpty) _ElectronicCard(p),
                          if (p.onlyElectronic && !p.canConfirm) ...[
                            const SizedBox(height: 12),
                            Text(_openCash(p, 'You cannot confirm yet'), style: _noteStyle(context)),
                          ],
                          if (p.tasks.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _methodCard(),
                          ],
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
    );
  }

  static TextStyle _noteStyle(BuildContext context) =>
      TextStyle(color: context.ez.textStrong, fontSize: 13, fontWeight: FontWeight.w600);

  Widget? _bottomBar(List<Widget> buttons) => buttons.isEmpty
      ? null
      : SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: buttons,
            ),
          ),
        );

  Widget _bottomButton(CodReconcileProvider p,
          {required IconData icon, required String label, VoidCallback? onPressed}) =>
      FilledButton.icon(
        // Off while the list reloads too: the figures are about to change.
        onPressed: p.isBusy ? null : onPressed,
        icon: p.isSubmitting
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(icon),
        label: Text(label),
      );

  List<Widget> _cashCards(CodReconcileProvider p) {
    final ez = context.ez;
    final all = p.selected.length == p.tasks.length;
    return [
      FleetWalletCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Pending COD', style: TextStyle(color: Colors.white60, fontSize: 12)),
            const SizedBox(height: 4),
            Text('${amount2(p.pending?.totalPendingCod ?? '0')} QAR',
                style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: Text('${p.selected.length} of ${p.tasks.length} selected · ${qar(p.selectedAmount)}',
                style: TextStyle(color: ez.textMuted, fontSize: 13)),
          ),
          TextButton(
            onPressed: p.isBusy
                ? null
                : () => _changeSelection(all ? p.clearSelection : p.selectAll),
            child: Text(all ? 'Clear' : 'Select all'),
          ),
        ],
      ),
      if (p.doorRefunds != '0.00')
        Text(_refundsLine(p), style: _noteStyle(context)),
      if (p.selected.isNotEmpty && p.needsAllCash)
        Text(
            'Your refunds are more than the cash you ticked. '
            'Hand in all your cash orders together.',
            style: _noteStyle(context)),
      const SizedBox(height: 4),
      FleetCard(
        title: 'Orders with cash to hand in',
        icon: Icons.local_atm,
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final t in p.tasks) ...[
                _taskRow(p, t),
                if (p.splitTask == t) _splitActions(p, t),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
    ];
  }

  Widget _taskRow(CodReconcileProvider p, CodPendingTask t) {
    final ez = context.ez;
    final cash = p.cashOf(t);
    final muted = TextStyle(fontSize: 12, color: ez.textMuted);
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      controlAffinity: ListTileControlAffinity.leading,
      value: p.selected.contains(t.taskId),
      onChanged: p.isBusy ? null : (_) => _changeSelection(() => p.toggle(t.taskId)),
      // Side by side when they fit; large text puts the amount under the name.
      title: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          children: [
            Text(t.customerName ?? t.taskNumber,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            Text('${amount2(cash)} QAR',
                style: TextStyle(fontWeight: FontWeight.w700, color: ez.textStrong)),
          ],
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              [t.orderNumber ?? t.taskNumber, dateTimeShort(t.codCollectedAt)]
                  .where((s) => s.isNotEmpty)
                  .join(' · '),
              style: muted),
          for (final l in p.legsOf(t)) Text('${_part(l.method, l.amount)} already paid', style: muted),
          if (t.needsHandin == true && !aboveZero(cash)) Text('Refunded: submit to close', style: muted),
        ],
      ),
    );
  }

  Widget _splitActions(CodReconcileProvider p, CodPendingTask t) => Wrap(
        spacing: 8,
        children: [
          TextButton.icon(
            onPressed: p.isBusy ? null : () => _editSplit(t),
            icon: const Icon(Icons.call_split, size: 18),
            label: const Text('Customer paid part electronically'),
          ),
          if (p.split != null)
            TextButton.icon(
              onPressed: p.isBusy ? null : p.clearSplit,
              icon: const Icon(Icons.undo, size: 18),
              label: const Text('Undo'),
            ),
        ],
      );

  Widget _methodCard() => FleetCard(
        title: 'Payment method',
        icon: Icons.account_balance_wallet,
        child: Wrap(
          spacing: 8,
          children: [
            for (final m in kEnabledSettleMethods)
              ChoiceChip(
                label: Text(_methodName(m)),
                selected: _method == m,
                onSelected: (_) => setState(() => _method = m),
              ),
          ],
        ),
      );
}

/// What the customers paid electronically: for the driver to check, not to pick.
/// Every hand-in closes all of it.
class _ElectronicCard extends StatelessWidget {
  const _ElectronicCard(this.p);
  final CodReconcileProvider p;

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    final strong = TextStyle(fontWeight: FontWeight.w700, color: ez.textStrong);
    final muted = TextStyle(fontSize: 12.5, color: ez.textMuted);
    return FleetCard(
      title: 'Already paid electronically',
      icon: Icons.credit_score,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final i in p.electronicItems)
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(i.customerName ?? i.orderNumber ?? i.taskNumber ?? 'Payment',
                        style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 14, color: ez.textStrong)),
                    Text(
                        [i.orderNumber ?? i.taskNumber ?? '', dateTimeShort(i.collectedAt)]
                            .where((s) => s.isNotEmpty)
                            .join(' · '),
                        style: muted),
                    for (final l in i.legs)
                      Text(
                          [
                            _part(l.method, l.amount),
                            if (l.reference.isNotEmpty) 'Ref ${l.reference}',
                          ].join(' · '),
                          style: TextStyle(fontSize: 13, color: ez.textStrong)),
                  ],
                ),
              ),
            ),
          Divider(height: 1, color: ez.surfaceBorder),
          const SizedBox(height: 12),
          for (final e in p.electronicTotals.entries)
            if (sumMoney([e.value]) != '0.00')
              MergeSemantics(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(children: [
                    Expanded(child: Text('Total ${_methodName(e.key)}', style: strong)),
                    const SizedBox(width: 8),
                    Text('${amount2(e.value)} QAR', style: strong),
                  ]),
                ),
              ),
          const SizedBox(height: 8),
          Text('These go to the office with your next hand-in. Check them against your orders.',
              style: muted),
        ],
      ),
    );
  }
}
