import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/order.dart';
import '../state/duty_provider.dart';
import '../state/orders_provider.dart';
import '../theme.dart';

/// Opens the Edit Loc form in its own modal sheet. The form is a separate
/// StatefulWidget route, so its field state survives the (provider-driven)
/// rebuilds of the task detail sheet underneath.
Future<void> showEditLocForm(BuildContext context, Order order) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: false,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => EditLocForm(order: order),
  );
}

/// Zone / street / building / unit editor with optional "Use my GPS".
class EditLocForm extends StatefulWidget {
  const EditLocForm({super.key, required this.order});
  final Order order;

  @override
  State<EditLocForm> createState() => _EditLocFormState();
}

class _EditLocFormState extends State<EditLocForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _zone;
  late final TextEditingController _street;
  late final TextEditingController _building;
  late final TextEditingController _unit;
  GeoPoint? _fix;
  bool _locating = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = widget.order.dropoffPlace;
    _zone = TextEditingController(text: p?.zone ?? '');
    _street = TextEditingController(text: p?.street ?? '');
    _building = TextEditingController(text: p?.building ?? '');
    _unit = TextEditingController(text: p?.unit ?? '');
  }

  @override
  void dispose() {
    _zone.dispose();
    _street.dispose();
    _building.dispose();
    _unit.dispose();
    super.dispose();
  }

  String? _nonNegInt(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return null;
    final n = int.tryParse(t);
    return (n == null || n < 0) ? 'Numbers only' : null;
  }

  String? _blankToNull(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _useGps() async {
    setState(() {
      _locating = true;
      _error = null;
    });
    final fix = await context.read<DutyProvider>().locationFix();
    if (!mounted) return;
    // Inline error: a SnackBar would render behind this modal sheet.
    setState(() {
      _locating = false;
      if (fix != null) {
        _fix = fix;
      } else {
        _error = 'Could not get a GPS fix';
      }
    });
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    if (_fix == null && [_zone, _street, _building, _unit].every((c) => _blankToNull(c) == null)) {
      setState(() => _error = 'Enter at least one field to save');
      return;
    }
    context.read<OrdersProvider>().editLocation(
          widget.order.id,
          zone: _blankToNull(_zone),
          street: _blankToNull(_street),
          building: _blankToNull(_building),
          unit: _blankToNull(_unit),
          lat: _fix?.lat,
          lng: _fix?.lng,
        );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          EzzyColors.cardPadding, 0, EzzyColors.cardPadding, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Edit location',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: ez.textStrong)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _field(_zone, 'Zone', number: true)),
              const SizedBox(width: 8),
              Expanded(child: _field(_street, 'Street', number: true)),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: _field(_building, 'Building', number: true)),
              const SizedBox(width: 8),
              Expanded(child: _field(_unit, 'Unit')),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              OutlinedButton.icon(
                icon: _locating
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.my_location, size: 18),
                label: const Text('Use my GPS'),
                onPressed: _locating ? null : _useGps,
              ),
              const SizedBox(width: 10),
              if (_fix != null)
                Text('GPS captured', style: TextStyle(fontSize: 12.5, color: ez.textMuted)),
            ]),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(fontSize: 13, color: EzzyColors.danger)),
            ],
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
              ),
              const SizedBox(width: 8),
              Expanded(child: FilledButton(onPressed: _submit, child: const Text('Submit'))),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, {bool number = false}) => TextFormField(
        controller: c,
        decoration: InputDecoration(labelText: label, isDense: true),
        keyboardType: number ? TextInputType.number : TextInputType.text,
        validator: number ? _nonNegInt : null,
        onChanged: (_) => _clearError(),
      );
}
