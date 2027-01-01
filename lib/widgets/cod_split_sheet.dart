import 'package:material_ui/material_ui.dart';
import '../config/settle_methods.dart';
import '../models/json_utils.dart';
import '../state/cod_reconcile_provider.dart';
import '../theme.dart';
import 'fmt.dart';

/// Asks how one order was paid. [parts] ({method: amount}) fills the fields and
/// [total] is what they must add up to. Returns the new parts, or null.
Future<Map<String, String>?> showCodSplitSheet(BuildContext context,
        {required String total, required Map<String, String> parts}) =>
    showModalBottomSheet<Map<String, String>>(
      context: context,
      useRootNavigator: false,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => CodSplitSheet(total: total, parts: parts),
    );

class CodSplitSheet extends StatefulWidget {
  const CodSplitSheet({super.key, required this.total, required this.parts});
  final String total;
  final Map<String, String> parts;

  @override
  State<CodSplitSheet> createState() => _CodSplitSheetState();
}

class _CodSplitSheetState extends State<CodSplitSheet> {
  late final _fields = {
    for (final m in kEnabledSplitMethods) m: TextEditingController(text: widget.parts[m] ?? ''),
  };

  /// Parts in a method that is switched off: shown, not editable, and kept.
  late final _kept = {
    for (final e in widget.parts.entries)
      if (!_fields.containsKey(e.key)) e.key: e.value,
  };

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> get _parts => {
        for (final e in _fields.entries)
          if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
        ..._kept,
      };

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    final parts = _parts;
    final problem = codSplitProblem(parts, widget.total);
    final typed = parts.values.every(isTypedAmount);
    final left = subtractMoney(widget.total, sumMoney(parts.values.where(isTypedAmount)));
    final String? hint = left.startsWith('-')
        ? 'Too much by ${qar(left.substring(1))}'
        : aboveZero(left)
            ? 'Left ${qar(left)}'
            : typed
                ? problem
                : null;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          EzzyColors.cardPadding, 0, EzzyColors.cardPadding, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('How did the customer pay?',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: ez.textStrong)),
            const SizedBox(height: 4),
            Text('Total to match ${qar(widget.total)}', style: TextStyle(color: ez.textMuted)),
            const SizedBox(height: 12),
            for (final MapEntry(key: method, value: controller) in _fields.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: controller,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: kMethodNames[method] ?? method,
                    prefixText: 'QAR ',
                    isDense: true,
                    errorText: isTypedAmount(controller.text) ? null : 'Use a number like 250.00',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            for (final e in _kept.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text('${kMethodNames[e.key] ?? e.key} ${qar(e.value)}',
                    style: TextStyle(fontWeight: FontWeight.w600, color: ez.textStrong)),
              ),
            Semantics(
              liveRegion: true,
              child: Text(hint ?? '', style: TextStyle(fontSize: 13, color: ez.textStrong)),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextButton(
                    onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: problem == null ? () => Navigator.of(context).pop(parts) : null,
                  child: const Text('Save'),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
