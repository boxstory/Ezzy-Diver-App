import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/order.dart';

class ProofResult {
  final String photoPath;
  final String? receivedBy;
  final String? otp;
  const ProofResult(this.photoPath, {this.receivedBy, this.otp});
}

/// Photo (required), plus who received it and the customer's delivery code
/// (both optional, gap B12). Returns null if cancelled.
Future<ProofResult?> showProofDialog(BuildContext context, Order order) {
  return showDialog<ProofResult>(context: context, builder: (_) => _ProofDialog(order: order));
}

class _ProofDialog extends StatefulWidget {
  const _ProofDialog({required this.order});
  final Order order;
  @override
  State<_ProofDialog> createState() => _ProofDialogState();
}

class _ProofDialogState extends State<_ProofDialog> {
  XFile? _photo;
  final _receivedBy = TextEditingController();
  final _otp = TextEditingController();

  @override
  void dispose() {
    _receivedBy.dispose();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource src) async {
    final f = await ImagePicker().pickImage(source: src, imageQuality: 70, maxWidth: 1600);
    if (f != null) setState(() => _photo = f);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Proof of Delivery for ${widget.order.id}'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Take a photo as proof of delivery.'),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            FilledButton.tonalIcon(onPressed: () => _pick(ImageSource.camera), icon: const Icon(Icons.photo_camera), label: const Text('Camera')),
            const SizedBox(width: 8),
            TextButton.icon(onPressed: () => _pick(ImageSource.gallery), icon: const Icon(Icons.photo), label: const Text('Gallery')),
          ]),
          if (_photo != null) ...[
            const SizedBox(height: 12),
            ClipRRect(borderRadius: BorderRadius.circular(8),
                child: Image.file(File(_photo!.path), height: 160, fit: BoxFit.cover)),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _receivedBy,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Received by (optional)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _otp,
            keyboardType: TextInputType.number,
            maxLength: 8,
            decoration: const InputDecoration(labelText: 'Delivery code from customer (optional)', border: OutlineInputBorder()),
          ),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.green.shade600, foregroundColor: Colors.white),
            onPressed: _photo == null
                ? null
                : () => Navigator.pop(
                      context,
                      ProofResult(_photo!.path,
                          receivedBy: _receivedBy.text.trim().isEmpty ? null : _receivedBy.text.trim(),
                          otp: _otp.text.trim().isEmpty ? null : _otp.text.trim()),
                    ),
            child: const Text('Save'),
          ),
        ],
      );
}

/// Returns the failure reason, or null if cancelled.
Future<String?> showFailureDialog(BuildContext context, Order order) {
  return showDialog<String>(context: context, builder: (_) => _FailureDialog(order: order));
}

class _FailureDialog extends StatefulWidget {
  const _FailureDialog({required this.order});
  final Order order;
  @override
  State<_FailureDialog> createState() => _FailureDialogState();
}

class _FailureDialogState extends State<_FailureDialog> {
  final _c = TextEditingController();
  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Reason for Failed Delivery of ${widget.order.id}'),
        content: TextField(
          controller: _c,
          maxLines: 4,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(hintText: 'e.g., Recipient not home...', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade600, foregroundColor: Colors.white),
            onPressed: _c.text.trim().isEmpty ? null : () => Navigator.pop(context, _c.text.trim()),
            child: const Text('Save'),
          ),
        ],
      );
}

/// Native date + time pickers. Returns the chosen local date and time,
/// or null if cancelled (gap 8: a real DateTime, not a display string).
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
  final when = DateTime(date.year, date.month, date.day, time.hour, time.minute);
  if (when.isBefore(now)) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please pick a time in the future.')));
    }
    return null;
  }
  return when;
}
