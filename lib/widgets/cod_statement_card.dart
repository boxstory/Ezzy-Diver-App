import 'package:material_ui/material_ui.dart';
import '../config/settle_methods.dart';
import '../models/cod_statement.dart';
import '../theme.dart';
import 'fleet/fleet_widgets.dart';
import 'fmt.dart';

/// One line of a hand-in statement. [amount] is ready to show; null on a line
/// that only names an order or says something. [indent] marks a part of the order above.
typedef StatementLine = ({
  String label,
  String? amount,
  String reference,
  bool indent,
  bool strong,
});

typedef StatementSection = ({String title, List<StatementLine> lines});

/// The statement in words, shared by the page and the PDF slip so both always say
/// the same. No customer name: the slip leaves the app.
List<StatementSection> statementSections(CodStatement s) {
  StatementLine line(String label, String? amount,
          {String reference = '', bool indent = false, bool strong = false}) =>
      (
        label: label,
        amount: amount == null ? null : '${amount2(amount)} QAR',
        reference: reference,
        indent: indent,
        strong: strong,
      );
  String name(String method) => kMethodNames[method] ?? method;

  return [
    if (!s.isConfirmation)
      (
        title: 'Cash orders',
        lines: [
          for (final i in s.cashItems) line(i.orderNumber ?? i.taskNumber ?? 'Order', i.amount),
          if (sumMoney([s.cashAdjustment]) != '0.00') line('Adjustment', s.cashAdjustment),
          line('Cash handed in', s.cash, strong: true),
          if (s.cash.startsWith('-'))
            line('Below zero: the office pays the driver ${qar(s.cash.substring(1))}.', null),
        ],
      ),
    if (s.electronicItems.isNotEmpty)
      (
        title: 'Electronic payments',
        lines: [
          for (final i in s.electronicItems) ...[
            line(i.orderNumber ?? i.taskNumber ?? 'Payment', null),
            for (final l in i.legs)
              line(name(l.method), l.amount, reference: l.reference, indent: true),
          ],
          for (final e in s.electronicTotals.entries)
            if (sumMoney([e.value]) != '0.00') line('Total ${name(e.key)}', e.value, strong: true),
        ],
      ),
    (title: '', lines: [line('Total', s.total, strong: true)]),
  ];
}

class CodStatementCard extends StatelessWidget {
  const CodStatementCard(this.statement, {super.key});
  final CodStatement statement;

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    return FleetCard(
      title: 'Statement',
      icon: Icons.request_quote,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final section in statementSections(statement)) ...[
            if (section.title.isEmpty)
              Divider(height: 20, color: ez.surfaceBorder)
            else
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Text(section.title, style: TextStyle(fontSize: 12.5, color: ez.textMuted)),
              ),
            for (final l in section.lines) _line(context, l),
          ],
        ],
      ),
    );
  }

  Widget _line(BuildContext context, StatementLine l) {
    final ez = context.ez;
    final style = TextStyle(
        fontSize: 13.5,
        fontWeight: l.strong ? FontWeight.w700 : FontWeight.w500,
        color: ez.textStrong);
    return MergeSemantics(
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(l.indent ? 12 : 0, 4, 0, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(l.label, style: style)),
                if (l.amount case final amount?) ...[
                  const SizedBox(width: 8),
                  Text(amount, style: style),
                ],
              ],
            ),
            if (l.reference.isNotEmpty)
              Text('Ref ${l.reference}', style: TextStyle(fontSize: 12.5, color: ez.textMuted)),
          ],
        ),
      ),
    );
  }
}
