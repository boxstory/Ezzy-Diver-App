import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/order.dart';
import '../models/parsed_address.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';
import '../state/orders_provider.dart';
import '../theme.dart';
import 'zone_grid.dart';

/// Opens the AI Parse flow in its own modal sheet. Like [EditLocForm], it is a
/// separate StatefulWidget route so its text / result state survives the
/// provider-driven rebuilds of the task detail sheet underneath.
Future<void> showAiParseFlow(BuildContext context, Order order) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: false,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => AiParseFlow(order: order),
  );
}

/// Input raw address → Parse → preview as a zone grid → Confirm (editLocation).
class AiParseFlow extends StatefulWidget {
  const AiParseFlow({super.key, required this.order});
  final Order order;

  @override
  State<AiParseFlow> createState() => _AiParseFlowState();
}

class _AiParseFlowState extends State<AiParseFlow> {
  late final TextEditingController _text;
  bool _parsing = false;
  ParsedAddress? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: widget.order.address);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _parse() async {
    final api = context.read<ApiService>();
    setState(() {
      _parsing = true;
      _result = null;
      _error = null;
    });
    try {
      final p = await api.parseOrderAddress(widget.order.id, _text.text);
      if (!mounted) return;
      setState(() {
        _parsing = false;
        _result = p;
      });
    } on ApiException catch (e) {
      _fail(e.userMessage);
    } catch (_) {
      _fail('Could not parse the address. Try again or use Edit Loc.');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    // Inline (not a SnackBar): the sheet's messenger belongs to the screen
    // under the modal, so a SnackBar would be hidden behind it.
    setState(() {
      _parsing = false;
      _error = message;
    });
  }

  static bool _blank(String? v) => v == null || v.trim().isEmpty;
  static bool _isEmpty(ParsedAddress p) =>
      _blank(p.zone) && _blank(p.street) && _blank(p.building) && _blank(p.unit);

  void _confirm() {
    final p = _result;
    if (p == null || _isEmpty(p)) return;
    context.read<OrdersProvider>().editLocation(
          widget.order.id,
          zone: p.zone,
          street: p.street,
          building: p.building,
          unit: p.unit,
        );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    final p = _result;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          EzzyColors.cardPadding, 0, EzzyColors.cardPadding, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('AI Parse address',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: ez.textStrong)),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            minLines: 2,
            maxLines: 5,
            enabled: !_parsing,
            onChanged: (_) {
              if (_result != null || _error != null) {
                setState(() {
                  _result = null;
                  _error = null;
                });
              }
            },
            decoration: const InputDecoration(labelText: 'Address text', isDense: true),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(fontSize: 13, color: EzzyColors.danger)),
          ],
          if (p != null) ...[
            const SizedBox(height: 12),
            ZoneGrid(Place(
              zone: p.zone,
              street: p.street,
              building: p.building,
              unit: p.unit,
              area: p.area,
              precision: null,
              isCustomer: true,
            )),
            if (_isEmpty(p)) ...[
              const SizedBox(height: 6),
              const Text('Nothing could be read from this address. Edit the text or use Edit Loc.',
                  style: TextStyle(fontSize: 13, color: EzzyColors.danger)),
            ],
            if (p.confidence != null) ...[
              const SizedBox(height: 6),
              Text('Confidence ${(p.confidence! * 100).round()}%',
                  style: TextStyle(fontSize: 12.5, color: ez.textMuted)),
            ],
          ],
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: p == null
                  ? FilledButton(
                      onPressed: _parsing ? null : _parse,
                      child: _parsing
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Parse'),
                    )
                  : FilledButton(onPressed: _isEmpty(p) ? null : _confirm, child: const Text('Confirm')),
            ),
          ]),
          if (p != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: () => setState(() => _result = null), child: const Text('Edit text')),
            ),
        ]),
      ),
    );
  }
}
