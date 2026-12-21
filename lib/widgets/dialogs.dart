import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/order.dart';
import 'fmt.dart';

class ProofResult {
  final String photoPath;
  final String? receivedBy;
  final String? otp;

  /// COD handover (only meaningful when the order carries COD). Money is kept
  /// as 2-decimal-place strings (QAR), never parsed to a double.
  final bool codCollected;
  final String? collectedAmount;
  final String? paymentMethod;
  final Map<String, String>? paymentSplit;
  final String? paymentReference;
  final String? feeUnpaidReason;
  final bool refundPaid;
  final String? refundAmount;
  final String? signaturePath;
  final double? lat;
  final double? lng;

  const ProofResult(
    this.photoPath, {
    this.receivedBy,
    this.otp,
    this.codCollected = false,
    this.collectedAmount,
    this.paymentMethod,
    this.paymentSplit,
    this.paymentReference,
    this.feeUnpaidReason,
    this.refundPaid = false,
    this.refundAmount,
    this.signaturePath,
    this.lat,
    this.lng,
  });
}

/// Pure save-gating for the proof form, so the money rules can be verified
/// without a camera. Every amount is a decimal string — no float round-trips.
class ProofDraft {
  const ProofDraft({
    required this.hasCollect,
    required this.fee,
    required this.hasPhoto,
    required this.amount,
    required this.method,
    required this.splitEnabled,
    required this.split,
    required this.feeCollected,
    required this.feeUnpaidReason,
  });

  final bool hasCollect;
  final String fee; // collect.fee; '0.00' when there is no separate fee
  final bool hasPhoto;
  final String amount; // raw amount-collected text
  final String method; // cash|pos|fawran, '' when unselected
  final bool splitEnabled;
  final Map<String, String> split; // method -> amount text (only when split on)
  final bool feeCollected; // true = customer paid the fee (no reason needed)
  final String? feeUnpaidReason;

  static final _moneyRe = RegExp(r'^\d+(\.\d{1,2})?$');

  bool get amountValid => _moneyRe.hasMatch(amount.trim());
  bool get amountIsZero => amountValid && sumMoney([amount.trim()]) == '0.00';
  bool get methodNeeded => amountValid && !amountIsZero;
  bool get feeReasonNeeded => hasCollect && fee != '0.00' && !feeCollected;

  /// When a split is on, its parts must sum exactly to the collected amount.
  bool get splitBalances {
    if (!splitEnabled) return true;
    if (!amountValid) return false;
    return sumMoney(split.values) == sumMoney([amount.trim()]);
  }

  bool get canSave {
    if (!hasPhoto) return false;
    if (!hasCollect) return true;
    if (!amountValid || amountIsZero) return false;
    if (methodNeeded && method.isEmpty) return false;
    if (!splitBalances) return false;
    if (feeReasonNeeded && (feeUnpaidReason == null || feeUnpaidReason!.isEmpty)) return false;
    return true;
  }
}

/// Photo (required), plus money collected at the door, who received it and the
/// customer's delivery code. Returns null if cancelled.
Future<ProofResult?> showProofDialog(BuildContext context, Order order) {
  return showDialog<ProofResult>(
      context: context, builder: (_) => ProofDialogBody(order: order));
}

/// The proof-of-delivery dialog body. Public (with test seams) so the money
/// UI can be pumped directly in widget tests without the camera.
class ProofDialogBody extends StatefulWidget {
  const ProofDialogBody({
    super.key,
    required this.order,
    this.initialPhotoPath,
    this.initialAmount,
  });
  final Order order;

  /// Test seam: pretend a photo was already taken.
  final String? initialPhotoPath;

  /// Test seam: pre-fill the amount field.
  final String? initialAmount;

  @override
  State<ProofDialogBody> createState() => _ProofDialogBodyState();
}

class _ProofDialogBodyState extends State<ProofDialogBody> {
  String? _photoPath;
  String? _signaturePath;
  final _receivedBy = TextEditingController();
  final _otp = TextEditingController();
  final _reference = TextEditingController();
  late final TextEditingController _amount;
  final _splitCash = TextEditingController();
  final _splitPos = TextEditingController();
  final _splitFawran = TextEditingController();
  late final TextEditingController _refund;

  String _method = '';
  bool _splitEnabled = false;
  bool _feeCollected = true;
  String? _feeUnpaidReason;
  bool _refundPaid = false;

  Collect? get _collect => widget.order.collect;
  bool get _hasCollect => _collect != null;

  @override
  void initState() {
    super.initState();
    _photoPath = widget.initialPhotoPath;
    // Seed with the full collectable (cod + fee), the figure the driver is told
    // to collect; editable down for a part payment (spec FLUTTER_CHANGES §1b).
    _amount = TextEditingController(text: widget.initialAmount ?? _collect?.amount ?? '');
    _refund = TextEditingController(text: widget.order.refund?.amount ?? '');
  }

  @override
  void dispose() {
    _receivedBy.dispose();
    _otp.dispose();
    _reference.dispose();
    _amount.dispose();
    _splitCash.dispose();
    _splitPos.dispose();
    _splitFawran.dispose();
    _refund.dispose();
    super.dispose();
  }

  Map<String, String> get _split {
    final m = <String, String>{};
    void add(String k, TextEditingController c) {
      final v = c.text.trim();
      if (v.isNotEmpty) m[k] = v;
    }
    add('cash', _splitCash);
    add('pos', _splitPos);
    add('fawran', _splitFawran);
    return m;
  }

  ProofDraft get _draft => ProofDraft(
        hasCollect: _hasCollect,
        fee: _collect?.fee ?? '0.00',
        hasPhoto: _photoPath != null,
        amount: _amount.text,
        method: _method,
        splitEnabled: _splitEnabled,
        split: _split,
        feeCollected: _feeCollected,
        feeUnpaidReason: _feeUnpaidReason,
      );

  bool get _amountIsZero => _draft.amountIsZero;
  bool get _amountPositive => _draft.methodNeeded;
  bool get _showReference => _amountPositive && (_method == 'pos' || _method == 'fawran');
  bool get _hasFee => _hasCollect && _collect!.fee != '0.00';

  Future<void> _pick(ImageSource src) async {
    final f = await ImagePicker().pickImage(source: src, imageQuality: 70, maxWidth: 1600);
    if (f != null) setState(() => _photoPath = f.path);
  }

  Future<void> _pickSignature() async {
    final f = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 70, maxWidth: 1200);
    if (f != null) setState(() => _signaturePath = f.path);
  }

  ProofResult _result() => ProofResult(
        _photoPath!,
        receivedBy: _receivedBy.text.trim().isEmpty ? null : _receivedBy.text.trim(),
        otp: _otp.text.trim().isEmpty ? null : _otp.text.trim(),
        codCollected: _hasCollect && !_amountIsZero,
        collectedAmount: _hasCollect ? _amount.text.trim() : null,
        paymentMethod: _amountPositive && _method.isNotEmpty ? _method : null,
        paymentSplit: _splitEnabled && _split.isNotEmpty ? _split : null,
        paymentReference:
            _showReference && _reference.text.trim().isNotEmpty ? _reference.text.trim() : null,
        feeUnpaidReason: _draft.feeReasonNeeded ? _feeUnpaidReason : null,
        refundPaid: widget.order.refund != null && _refundPaid,
        refundAmount:
            widget.order.refund != null && _refundPaid ? _refund.text.trim() : null,
        signaturePath: _signaturePath,
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Proof of Delivery for ${widget.order.id}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Take a photo as proof of delivery.'),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              FilledButton.tonalIcon(
                  onPressed: () => _pick(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera),
                  label: const Text('Camera')),
              const SizedBox(width: 8),
              TextButton.icon(
                  onPressed: () => _pick(ImageSource.gallery),
                  icon: const Icon(Icons.photo),
                  label: const Text('Gallery')),
            ]),
            if (_photoPath != null) ...[
              const SizedBox(height: 12),
              ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(File(_photoPath!), height: 160, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox(height: 160))),
            ],
            if (_hasCollect) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade300),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Collect ${qar(_collect!.amount)}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  if (_collect!.fee != '0.00')
                    Text('  (incl. delivery fee ${qar(_collect!.fee)})',
                        style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _amount,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                        labelText: 'Amount collected (QAR)', border: OutlineInputBorder()),
                  ),
                  if (_amountIsZero)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('If the customer paid nothing, report a failed delivery.',
                          style: TextStyle(color: Colors.red.shade700)),
                    ),
                  if (_amountPositive) ...[
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: _method.isEmpty ? null : _method,
                      decoration: const InputDecoration(
                          labelText: 'Payment method', border: OutlineInputBorder()),
                      items: const [
                        DropdownMenuItem(value: 'cash', child: Text('Cash')),
                        DropdownMenuItem(value: 'pos', child: Text('Card / POS')),
                        DropdownMenuItem(value: 'fawran', child: Text('Fawran')),
                      ],
                      onChanged: (v) => setState(() => _method = v ?? ''),
                    ),
                    if (_showReference) ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: _reference,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                            labelText: 'Payment reference', border: OutlineInputBorder()),
                      ),
                    ],
                    _switchRow('Customer paid two ways', _splitEnabled,
                        (v) => setState(() => _splitEnabled = v)),
                    if (_splitEnabled) ...[
                      _splitField('Cash', _splitCash),
                      _splitField('Card / POS', _splitPos),
                      _splitField('Fawran', _splitFawran),
                      if (!_draft.splitBalances)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('The split must add up to ${qar(_amount.text.trim())}.',
                              style: TextStyle(color: Colors.red.shade700, fontSize: 12)),
                        ),
                    ],
                  ],
                  if (_hasFee) ...[
                    const Divider(height: 20),
                    _switchRow('Customer paid the delivery fee', _feeCollected,
                        (v) => setState(() => _feeCollected = v)),
                    if (!_feeCollected)
                      DropdownButtonFormField<String>(
                        initialValue: _feeUnpaidReason,
                        decoration: const InputDecoration(
                            labelText: 'Why was the fee not collected?', border: OutlineInputBorder()),
                        items: const [
                          DropdownMenuItem(value: 'seller_pays', child: Text('Seller pays the fee')),
                          DropdownMenuItem(value: 'customer_refused', child: Text('Customer refused the fee')),
                        ],
                        onChanged: (v) => setState(() => _feeUnpaidReason = v),
                      ),
                  ],
                ]),
              ),
            ],
            if (widget.order.refund != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Refund to customer: ${qar(widget.order.refund!.amount)}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  _switchRow('Refund handed to customer', _refundPaid,
                      (v) => setState(() => _refundPaid = v)),
                  if (_refundPaid)
                    TextField(
                      controller: _refund,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                          labelText: 'Refund amount (QAR)', border: OutlineInputBorder()),
                    ),
                ]),
              ),
            ],
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: Text(_signaturePath == null ? 'Signature (optional)' : 'Signature captured ✓',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
              TextButton.icon(
                onPressed: _pickSignature,
                icon: const Icon(Icons.draw),
                label: const Text('Signature'),
              ),
            ]),
            TextField(
              controller: _receivedBy,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                  labelText: 'Received by (optional)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _otp,
              keyboardType: TextInputType.number,
              maxLength: 8,
              decoration: const InputDecoration(
                  labelText: 'Delivery code from customer (optional)', border: OutlineInputBorder()),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Colors.green.shade600, foregroundColor: Colors.white),
            onPressed: !_draft.canSave ? null : () => Navigator.pop(context, _result()),
            child: const Text('Save'),
          ),
        ],
      );

  /// A compact switch row. Avoids SwitchListTile, which asserts when placed
  /// inside a DecoratedBox (the amber/blue money panels).
  Widget _switchRow(String title, bool value, ValueChanged<bool> onChanged) => Row(
        children: [
          Expanded(child: Text(title)),
          Switch(value: value, onChanged: onChanged),
        ],
      );

  Widget _splitField(String label, TextEditingController c) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: '$label (QAR)', border: const OutlineInputBorder()),
        ),
      );
}

/// The backend's failed-delivery reason codes (BACKEND_CHANGES §3).
enum FailReason {
  customerNotHome('customer_not_home', 'Customer not home'),
  addressNotFound('address_not_found', 'Address not found'),
  customerRefused('customer_refused', 'Customer refused delivery'),
  customerUnreachable('customer_unreachable', 'Customer unreachable'),
  vehicleIssue('vehicle_issue', 'Vehicle issue'),
  wrongAddress('wrong_address', 'Wrong address'),
  customerRequestedReschedule('customer_requested_reschedule', 'Customer asked to reschedule'),
  codAmountDispute('cod_amount_dispute', 'COD amount dispute'),
  other('other', 'Other');

  const FailReason(this.wire, this.label);
  final String wire;
  final String label;
}

/// The result of the failure dialog: a required free-text [reason], a required
/// [reasonCode], and an optional evidence [photoPath].
class FailResult {
  final String reason;
  final String? reasonCode;
  final String? photoPath;
  const FailResult(this.reason, {this.reasonCode, this.photoPath});
}

/// Returns the failure result, or null if cancelled.
Future<FailResult?> showFailureDialog(BuildContext context, Order order) {
  return showDialog<FailResult>(context: context, builder: (_) => _FailureDialog(order: order));
}

class _FailureDialog extends StatefulWidget {
  const _FailureDialog({required this.order});
  final Order order;
  @override
  State<_FailureDialog> createState() => _FailureDialogState();
}

class _FailureDialogState extends State<_FailureDialog> {
  final _c = TextEditingController();
  FailReason? _code;
  String? _photoPath;

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  Future<void> _pick() async {
    final f = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 70, maxWidth: 1600);
    if (f != null) setState(() => _photoPath = f.path);
  }

  bool get _canSave => _code != null && _c.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Reason for Failed Delivery of ${widget.order.id}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            DropdownButtonFormField<FailReason>(
              initialValue: _code,
              decoration: const InputDecoration(labelText: 'Reason', border: OutlineInputBorder()),
              items: [
                for (final r in FailReason.values)
                  DropdownMenuItem(value: r, child: Text(r.label)),
              ],
              onChanged: (v) => setState(() => _code = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _c,
              maxLines: 3,
              maxLength: 1000,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                  labelText: 'Details', hintText: 'e.g., Recipient not home...', border: OutlineInputBorder()),
            ),
            Row(children: [
              Expanded(
                child: Text(_photoPath == null ? 'Photo (optional)' : 'Photo attached ✓',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
              TextButton.icon(onPressed: _pick, icon: const Icon(Icons.photo_camera), label: const Text('Photo')),
            ]),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade600, foregroundColor: Colors.white),
            onPressed: !_canSave
                ? null
                : () => Navigator.pop(
                    context, FailResult(_c.text.trim(), reasonCode: _code!.wire, photoPath: _photoPath)),
            child: const Text('Save'),
          ),
        ],
      );
}

/// Native date + time pickers. Returns the chosen local date and time,
/// or null if cancelled (gap 8: a real DateTime, not a display string).
/// Pure validity rule for a postpone time: any time in the future — later
/// *today* included (the backend has no "next day only" rule) — is accepted;
/// a time already past is rejected. Extracted so the rule is testable without
/// driving the Material date/time pickers.
///
/// NOTE: `postponeOrder` has no backend endpoint yet (Open Question a); the
/// chosen time is queued locally until the backend adds one.
@visibleForTesting
DateTime? postponeWhen(DateTime when, DateTime now) => when.isBefore(now) ? null : when;

Future<DateTime?> showPostponeDialog(BuildContext context, Order order) async {
  final now = DateTime.now();
  final date = await showDatePicker(
    context: context,
    helpText: 'Postpone ${order.id}',
    initialDate: now,
    firstDate: DateTime(now.year, now.month, now.day),
    lastDate: now.add(const Duration(days: 60)),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 10, minute: 0));
  if (time == null) return null;
  final chosen = postponeWhen(DateTime(date.year, date.month, date.day, time.hour, time.minute), now);
  if (chosen == null) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please pick a time in the future.')));
    }
    return null;
  }
  return chosen;
}
