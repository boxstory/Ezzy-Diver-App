import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import '../config/settle_methods.dart';
import '../models/json_utils.dart';
import '../models/order.dart';
import '../services/proof_camera.dart';
import '../theme.dart';
import 'fmt.dart';
import 'task_widgets.dart' show callPhone;
import 'top_notice.dart';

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
  final String method; // cash|pos|fawran|link, '' when unselected
  final bool splitEnabled;
  final Map<String, String> split; // method -> amount text (only when split on)
  final bool feeCollected; // true = customer paid the fee (no reason needed)
  final String? feeUnpaidReason;

  static final _moneyRe = RegExp(r'^\d+(\.\d{1,2})?$');

  bool get amountValid => _moneyRe.hasMatch(amount.trim());
  bool get amountIsZero => amountValid && sumMoney([amount.trim()]) == '0.00';
  bool get methodNeeded => amountValid && !amountIsZero;

  /// The method sent as the main one. A split names it itself: its largest part,
  /// the first on a tie, as the server works it out.
  String get mainMethod {
    if (!splitEnabled) return method;
    var main = '';
    var most = 0.0;
    for (final MapEntry(:key, :value) in split.entries) {
      final amount = double.tryParse(value.trim()) ?? 0;
      if (amount > most) (main, most) = (key, amount);
    }
    return main;
  }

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
    if (methodNeeded && mainMethod.isEmpty) return false;
    if (!splitBalances) return false;
    if (feeReasonNeeded && (feeUnpaidReason == null || feeUnpaidReason!.isEmpty)) return false;
    return true;
  }
}

/// Photo (required), plus money collected at the door, who received it and the
/// customer's delivery code. Returns null if cancelled.
Future<ProofResult?> showProofDialog(BuildContext context, Order order, {ProofResult? again, String? why}) {
  return Navigator.of(context).push<ProofResult>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => ProofDialogBody(order: order, again: again, why: why),
  ));
}

/// The proof-of-delivery dialog body. Public (with test seams) so the money
/// UI can be pumped directly in widget tests without the camera.
class ProofDialogBody extends StatefulWidget {
  const ProofDialogBody({
    super.key,
    required this.order,
    this.initialPhotoPath,
    this.initialAmount,
    this.again,
    this.why,
  });
  final Order order;

  /// Test seam: pretend a photo was already taken.
  final String? initialPhotoPath;

  /// Test seam: pre-fill the amount field.
  final String? initialAmount;

  /// What the driver entered last time, when the server refused it, and [why].
  final ProofResult? again;
  final String? why;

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
  /// One per split part that can be shown.
  late final _splitParts = {
    for (final m in _offered(widget.again?.paymentSplit?.keys ?? const [])) m: TextEditingController(),
  };
  late final TextEditingController _refund;

  String _method = '';
  bool _splitEnabled = false;
  bool _feeCollected = true;
  String? _feeUnpaidReason;
  bool _refundPaid = false;

  Collect? get _collect => widget.order.collect;
  bool get _hasCollect => _collect != null && _dirhams(_collect!.amount) > 0;

  @override
  void initState() {
    super.initState();
    final last = widget.again;
    _photoPath = last?.photoPath ?? widget.initialPhotoPath;
    // Seed with the full collectable (cod + fee), the figure the driver is told
    // to collect; editable down for a part payment (spec FLUTTER_CHANGES §1b).
    _amount = TextEditingController(
        text: last?.collectedAmount ?? widget.initialAmount ?? _collect?.amount ?? '');
    _refund = TextEditingController(text: last?.refundAmount ?? widget.order.refund?.amount ?? '');
    if (last == null) return;
    _signaturePath = last.signaturePath;
    _receivedBy.text = last.receivedBy ?? '';
    _otp.text = last.otp ?? '';
    _reference.text = last.paymentReference ?? '';
    _method = last.paymentMethod ?? '';
    _splitEnabled = last.paymentSplit != null;
    for (final MapEntry(:key, :value) in _splitParts.entries) {
      value.text = last.paymentSplit?[key] ?? '';
    }
    _feeCollected = last.feeUnpaidReason == null;
    _feeUnpaidReason = last.feeUnpaidReason;
    _refundPaid = last.refundPaid;
  }

  @override
  void dispose() {
    _receivedBy.dispose();
    _otp.dispose();
    _reference.dispose();
    _amount.dispose();
    for (final c in _splitParts.values) {
      c.dispose();
    }
    _refund.dispose();
    super.dispose();
  }

  Map<String, String> get _split => {
        for (final MapEntry(:key, :value) in _splitParts.entries)
          if (value.text.trim().isNotEmpty) key: value.text.trim(),
      };

  /// The methods that are on, then any that is off but was already entered.
  List<String> _offered(Iterable<String> entered) =>
      [...kEnabledSplitMethods, ...entered.where((m) => !kEnabledSplitMethods.contains(m))];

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
  /// The main method, or a part of the split, is one the customer pays electronically.
  bool get _showReference => _amountPositive && (_methodHasReference || _splitHasReference);
  bool get _methodHasReference => !_splitEnabled && const ['pos', 'fawran', 'link'].contains(_method);
  bool get _splitHasReference =>
      _splitEnabled && _split.entries.any((e) => e.key != 'cash' && aboveZero(e.value));
  bool get _hasFee => _hasCollect && _collect!.fee != '0.00';

  static int _dirhams(String s) => ((double.tryParse(s.trim()) ?? 0) * 100).round();

  /// What the customer owes at the door: without the fee when he did not pay it.
  int get _due => _dirhams(_collect!.amount) - (_hasFee && !_feeCollected ? _dirhams(_collect!.fee) : 0);

  /// Collected minus owed, in dirhams; 0 when it is right or not a number yet.
  int get _difference => _hasCollect && _draft.amountValid ? _dirhams(_amount.text) - _due : 0;
  String get _differenceText => _difference == 0
      ? ''
      : '${qar((_difference.abs() / 100).toStringAsFixed(2))} ${_difference < 0 ? 'less' : 'more'} than '
          '${qar((_due / 100).toStringAsFixed(2))}';

  bool get _refundOwed => widget.order.refund != null && _dirhams(widget.order.refund!.amount) > 0;

  /// The server refuses a delivery whose refund was not paid.
  bool get _canSave => _draft.canSave && (!_refundOwed || _refundPaid);

  /// Something would be lost by closing.
  bool get _started =>
      (_photoPath != null && _photoPath != widget.initialPhotoPath) ||
      _signaturePath != null ||
      _receivedBy.text.trim().isNotEmpty ||
      _otp.text.trim().isNotEmpty;

  Future<bool> _ask(String title, String text, {required String no, required String yes}) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(no)),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
          ],
        ),
      ) ??
      false;

  Future<void> _close() async {
    final leave = !_started ||
        await _ask('Leave without saving?', 'This delivery is not confirmed yet. The photo and what you typed are lost.',
            no: 'Stay', yes: 'Leave');
    if (leave && mounted) Navigator.pop(context);
  }

  Future<void> _confirm() async {
    if (_difference != 0 &&
        !await _ask('Is the amount right?', 'You entered ${qar(_amount.text.trim())}. That is $_differenceText.',
            no: 'Change it', yes: 'Yes, it is right')) {
      return;
    }
    if (mounted) Navigator.pop(context, _result());
  }

  Future<void> _pick(ImageSource src) async {
    final path = await ProofCamera.take(src, widget.order.id);
    if (path != null && mounted) setState(() => _photoPath = path);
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
        paymentMethod: _amountPositive && _draft.mainMethod.isNotEmpty ? _draft.mainMethod : null,
        paymentSplit: _splitEnabled && _split.isNotEmpty ? _split : null,
        paymentReference:
            _showReference && _reference.text.trim().isNotEmpty ? _reference.text.trim() : null,
        feeUnpaidReason: _draft.feeReasonNeeded ? _feeUnpaidReason : null,
        refundPaid: widget.order.refund != null && _refundPaid,
        refundAmount:
            widget.order.refund != null && _refundPaid ? _refund.text.trim() : null,
        signaturePath: _signaturePath,
      );

  /// The first unmet requirement, shown above the disabled Confirm button so
  /// the driver always knows why they can't save yet. Null once [canSave].
  String? get _missingReason {
    if (_canSave) return null;
    if (!_draft.hasPhoto) return 'Add a delivery photo to continue.';
    if (_hasCollect) {
      if (!_draft.amountValid) return 'Enter the amount collected.';
      if (_amountIsZero) return 'Amount is zero — mark it as a failed delivery instead.';
      if (_draft.methodNeeded && !_splitEnabled && _method.isEmpty) return 'Choose how the customer paid.';
      if (!_draft.splitBalances) return 'The split must add up to the amount collected.';
      if (_draft.feeReasonNeeded && (_feeUnpaidReason == null || _feeUnpaidReason!.isEmpty)) {
        return 'Say why the delivery fee was not collected.';
      }
    }
    if (_refundOwed && !_refundPaid) return 'Pay the refund to the customer, then switch it on.';
    return 'Complete the required fields.';
  }

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: Scaffold(
      backgroundColor: ez.scaffold,
      appBar: AppBar(
        title: const Text('Confirm delivery'),
        leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Cancel',
            onPressed: _close),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(children: [
          if (widget.why != null) ...[
            _card(
              context,
              bg: EzzyColors.dangerLight,
              border: EzzyColors.danger,
              child: Row(children: [
                const Icon(Icons.error_outline, color: EzzyColors.danger),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Not saved: ${widget.why}\nCorrect it and confirm again.',
                      style: const TextStyle(color: EzzyColors.grey900)),
                ),
              ]),
            ),
            const SizedBox(height: 16),
          ],
          _contextHeader(context),
          const SizedBox(height: 16),
          _photoCard(context),
          if (_hasCollect) ...[const SizedBox(height: 16), _moneyCard(context)],
          if (widget.order.refund != null) ...[const SizedBox(height: 16), _refundCard(context)],
          const SizedBox(height: 16),
          _recipientCard(context),
        ]),
      ),
      bottomNavigationBar: _bottomBar(context),
      ),
    );
  }

  // ── Section building blocks ───────────────────────────────────────────────

  Widget _card(BuildContext context, {required Widget child, Color? bg, Color? border}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: bg ?? context.ez.surface,
          borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
          border: Border.all(color: border ?? context.ez.surfaceBorder),
          boxShadow: bg == null ? context.ez.shadow : null,
        ),
        child: child,
      );

  Widget _sectionTitle(IconData icon, String text, {Color? color}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(children: [
          Icon(icon, size: 18, color: color ?? context.ez.textMuted),
          const SizedBox(width: 8),
          Text(text,
              style: TextStyle(
                  fontWeight: FontWeight.w700, color: color ?? context.ez.textStrong, fontSize: 15)),
        ]),
      );

  Widget _contextHeader(BuildContext context) {
    final o = widget.order;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [EzzyColors.navy, EzzyColors.navyGradient],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
        boxShadow: context.ez.shadow,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const CircleAvatar(
              radius: 20, backgroundColor: Colors.white24, child: Icon(Icons.person, color: Colors.white)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(o.recipientName.isEmpty ? 'Customer' : o.recipientName,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
              if (o.address.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(o.address,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ),
            ]),
          ),
        ]),
        if (_hasCollect) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: EzzyColors.gold, borderRadius: BorderRadius.circular(999)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.payments, size: 16, color: EzzyColors.navy),
              const SizedBox(width: 6),
              Text('Collect ${qar(_collect!.amount)}',
                  style: const TextStyle(color: EzzyColors.navy, fontWeight: FontWeight.w800)),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _photoCard(BuildContext context) {
    final ez = context.ez;
    if (_photoPath == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
          onTap: () => _pick(ImageSource.camera),
          child: Container(
            height: 156,
            width: double.infinity,
            decoration: BoxDecoration(
              color: ez.surface,
              borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
              border: Border.all(color: EzzyColors.danger.withValues(alpha: 0.45), width: 1.4),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.add_a_photo_outlined, size: 34, color: ez.textMuted),
              const SizedBox(height: 10),
              Text('Add delivery photo',
                  style: TextStyle(fontWeight: FontWeight.w700, color: ez.textStrong)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration:
                    BoxDecoration(color: EzzyColors.dangerLight, borderRadius: BorderRadius.circular(999)),
                child: const Text('Required',
                    style: TextStyle(color: EzzyColors.danger, fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        TextButton.icon(
            onPressed: () => _pick(ImageSource.gallery),
            icon: const Icon(Icons.photo_library_outlined, size: 18),
            label: const Text('Choose from gallery')),
      ]);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
      child: Stack(children: [
        Image.file(File(_photoPath!),
            height: 200,
            width: double.infinity,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(height: 200, color: ez.highlightBg)),
        Positioned(
          top: 8,
          left: 8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: EzzyColors.success, borderRadius: BorderRadius.circular(999)),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.check, color: Colors.white, size: 14),
              SizedBox(width: 4),
              Text('Photo added',
                  style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
        Positioned(
          bottom: 8,
          right: 8,
          child: Row(children: [
            _overlayBtn(Icons.photo_camera, 'Retake', () => _pick(ImageSource.camera)),
            const SizedBox(width: 8),
            _overlayBtn(Icons.photo_library, 'Gallery', () => _pick(ImageSource.gallery)),
          ]),
        ),
      ]),
    );
  }

  Widget _overlayBtn(IconData icon, String label, VoidCallback onTap) => Material(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, color: Colors.white, size: 16),
              const SizedBox(width: 4),
              Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
            ]),
          ),
        ),
      );

  /// The colour of a money card: a light panel, or in dark mode a faint tint that
  /// keeps the theme's light text readable.
  Color _tint(Color tone, Color light) =>
      context.ez.isDark ? Color.alphaBlend(tone.withValues(alpha: 0.12), context.ez.surface) : light;

  Color get _fieldFill => context.ez.isDark ? context.ez.surface : Colors.white;

  Color get _warnText => context.ez.isDark ? Colors.red.shade300 : Colors.red.shade700;

  Widget _moneyCard(BuildContext context) => _card(
        context,
        bg: _tint(EzzyColors.warning, EzzyColors.warningLight),
        border: EzzyColors.warning.withValues(alpha: 0.5),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _sectionTitle(Icons.payments_outlined, 'Payment', color: context.ez.textStrong),
          Text('Collect ${qar(_collect!.amount)}', style: const TextStyle(fontWeight: FontWeight.bold)),
          if (_collect!.fee != '0.00')
            Text('incl. delivery fee ${qar(_collect!.fee)}',
                style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 10),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
                labelText: 'Amount collected (QAR)',
                filled: true,
                fillColor: _fieldFill,
                border: const OutlineInputBorder()),
          ),
          if (_amountIsZero)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('If the customer paid nothing, report a failed delivery.',
                  style: TextStyle(color: _warnText)),
            ),
          if (_difference != 0 && !_amountIsZero)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_differenceText,
                  style: TextStyle(color: _warnText, fontWeight: FontWeight.w600)),
            ),
          if (_amountPositive) ...[
            const SizedBox(height: 8),
            // Paid two ways: the parts below say how, so there is nothing to choose.
            if (!_splitEnabled)
            DropdownButtonFormField<String>(
              initialValue: _method.isEmpty ? null : _method,
              decoration: InputDecoration(
                  labelText: 'Payment method',
                  filled: true,
                  fillColor: _fieldFill,
                  border: const OutlineInputBorder()),
              items: [
                for (final m in _offered([if (widget.again?.paymentMethod case final m?) m]))
                  DropdownMenuItem(value: m, child: Text(kMethodNames[m] ?? m)),
              ],
              onChanged: (v) => setState(() => _method = v ?? ''),
            ),
            if (_methodHasReference) _referenceField(),
            _switchRow('Customer paid two ways', _splitEnabled,
                (v) => setState(() => _splitEnabled = v)),
            if (_splitEnabled) ...[
              for (final m in _offered(widget.again?.paymentSplit?.keys ?? const []))
                _splitField(kMethodNames[m] ?? m, _splitParts[m]!),
              // Below the parts, so they stay put while the driver types.
              if (_splitHasReference) _referenceField(),
              if (!_draft.splitBalances)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('The split must add up to ${qar(_amount.text.trim())}.',
                      style: TextStyle(color: _warnText, fontSize: 12)),
                ),
            ],
          ],
          if (_hasFee) ...[
            const Divider(height: 20),
            _switchRow('Customer paid the delivery fee', _feeCollected,
                (v) => setState(() => _feeCollected = v)),
            if (!_feeCollected)
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _feeUnpaidReason,
                decoration: InputDecoration(
                    labelText: 'Why was the fee not collected?',
                    filled: true,
                    fillColor: _fieldFill,
                    border: const OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'seller_pays', child: Text('Seller pays the fee')),
                  DropdownMenuItem(value: 'customer_refused', child: Text('Customer refused the fee')),
                ],
                onChanged: (v) => setState(() => _feeUnpaidReason = v),
              ),
          ],
        ]),
      );

  Widget _referenceField() => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TextField(
          controller: _reference,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
              labelText: 'Payment reference',
              filled: true,
              fillColor: _fieldFill,
              border: const OutlineInputBorder()),
        ),
      );

  Widget _refundCard(BuildContext context) => _card(
        context,
        bg: _tint(EzzyColors.info, EzzyColors.infoLight),
        border: EzzyColors.info.withValues(alpha: 0.4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _sectionTitle(Icons.currency_exchange, 'Refund', color: context.ez.textStrong),
          Text('Refund to customer: ${qar(widget.order.refund!.amount)}',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          _switchRow('Refund handed to customer', _refundPaid,
              (v) => setState(() => _refundPaid = v)),
          if (_refundPaid)
            TextField(
              controller: _refund,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                  labelText: 'Refund amount (QAR)',
                  filled: true,
                  fillColor: _fieldFill,
                  border: const OutlineInputBorder()),
            ),
        ]),
      );

  Widget _recipientCard(BuildContext context) => _card(
        context,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _sectionTitle(Icons.how_to_reg_outlined, 'Recipient & code'),
          TextField(
            controller: _receivedBy,
            maxLength: 100,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
                labelText: 'Received by (optional)', counterText: '', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _otp,
            keyboardType: TextInputType.number,
            maxLength: 8,
            decoration: const InputDecoration(
                labelText: 'Delivery code (optional)',
                helperText: 'Code the customer received by SMS',
                counterText: '',
                border: OutlineInputBorder()),
          ),
          const Divider(height: 24),
          Row(children: [
            Icon(Icons.draw_outlined, size: 18, color: context.ez.textMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(_signaturePath == null ? 'Signature (optional)' : 'Signature captured ✓',
                  style: TextStyle(
                      color: _signaturePath == null ? context.ez.textMuted : EzzyColors.success,
                      fontWeight: _signaturePath == null ? FontWeight.normal : FontWeight.w600)),
            ),
            TextButton.icon(
              onPressed: _pickSignature,
              icon: const Icon(Icons.draw, size: 18),
              label: Text(_signaturePath == null ? 'Add' : 'Redo'),
            ),
          ]),
        ]),
      );

  Widget _bottomBar(BuildContext context) {
    final ez = context.ez;
    final missing = _missingReason;
    return Container(
      decoration: BoxDecoration(
        color: ez.surface,
        border: Border(top: BorderSide(color: ez.surfaceBorder)),
        boxShadow: ez.shadow,
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (missing != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                const Icon(Icons.info_outline, size: 16, color: EzzyColors.warning),
                const SizedBox(width: 6),
                Expanded(
                    child: Text(missing, style: TextStyle(color: ez.textMuted, fontSize: 13))),
              ]),
            ),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: EzzyColors.success,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                disabledBackgroundColor: ez.surfaceBorder,
                disabledForegroundColor: ez.textFaint,
              ),
              onPressed: _canSave ? _confirm : null,
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Confirm delivery',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            ),
          ),
        ]),
      ),
    );
  }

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

/// The result of the failure dialog: the [reason] in words (the chosen reason's own
/// name when the driver typed nothing), its [reasonCode], and an optional [photoPath].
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

  /// One call often saves the trip for these.
  bool get _callFirst => const {
        FailReason.customerNotHome,
        FailReason.customerUnreachable,
        FailReason.addressNotFound,
        FailReason.wrongAddress,
      }.contains(_code);

  /// The reasons say it all, except "Other".
  bool get _needsDetails => _code == FailReason.other;
  bool get _canSave => _code != null && (!_needsDetails || _c.text.trim().isNotEmpty);

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Reason for Failed Delivery of ${widget.order.displayNumber}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            DropdownButtonFormField<FailReason>(
              isExpanded: true, // the longest reason is wider than the dialog on a phone
              initialValue: _code,
              decoration: const InputDecoration(labelText: 'Reason', border: OutlineInputBorder()),
              items: [
                for (final r in FailReason.values)
                  DropdownMenuItem(value: r, child: Text(r.label)),
              ],
              onChanged: (v) => setState(() => _code = v),
            ),
            if (_callFirst && (widget.order.recipientPhone ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(children: [
                  const Expanded(
                      child: Text('Did you call the customer?', style: TextStyle(fontWeight: FontWeight.w600))),
                  OutlinedButton.icon(
                    onPressed: () => callPhone(widget.order.recipientPhone!),
                    icon: const Icon(Icons.call, size: 18),
                    label: const Text('Call'),
                  ),
                ]),
              ),
            if (_code == FailReason.customerRequestedReschedule)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('To deliver it on another day, cancel this and use the calendar button. '
                    'Failed sends the parcel back.',
                    style: TextStyle(
                        color: context.ez.isDark ? Colors.red.shade300 : Colors.red.shade700, fontSize: 12.5)),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _c,
              maxLines: 3,
              maxLength: 1000,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                  labelText: _needsDetails ? 'Details (required)' : 'Details (optional)',
                  hintText: 'e.g., Called twice, no answer', border: const OutlineInputBorder()),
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
                    context, FailResult(_c.text.trim().isEmpty ? _code!.label : _c.text.trim(), reasonCode: _code!.wire, photoPath: _photoPath)),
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
    helpText: 'Postpone ${order.displayNumber}',
    // Tomorrow: today at 10:00 has usually passed.
    initialDate: DateTime(now.year, now.month, now.day + 1),
    firstDate: DateTime(now.year, now.month, now.day),
    lastDate: now.add(const Duration(days: 60)),
  );
  if (date == null || !context.mounted) return null;
  final today = DateUtils.isSameDay(date, now);
  final time = await showTimePicker(
    context: context,
    helpText: 'Time on ${shortDate(date)}',
    initialTime: today ? TimeOfDay(hour: (now.hour + 2).clamp(0, 23), minute: 0) : const TimeOfDay(hour: 10, minute: 0),
  );
  if (time == null) return null;
  final chosen =
      postponeWhen(DateTime(date.year, date.month, date.day, time.hour, time.minute), DateTime.now());
  if (chosen == null) {
    if (context.mounted) showTopNotice(context, 'That time has passed. The order was not postponed.');
    return null;
  }
  return chosen;
}
