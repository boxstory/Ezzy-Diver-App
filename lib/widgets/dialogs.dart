import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/order.dart';

/// Returns the local file path of the proof photo, or null if cancelled.
Future<String?> showProofDialog(BuildContext context, Order order) {
  return showDialog<String>(context: context, builder: (_) => _ProofDialog(order: order));
}

class _ProofDialog extends StatefulWidget {
  const _ProofDialog({required this.order});
  final Order order;
  @override
  State<_ProofDialog> createState() => _ProofDialogState();
}

class _ProofDialogState extends State<_ProofDialog> {
  XFile? _photo;

  Future<void> _pick(ImageSource src) async {
    final f = await ImagePicker().pickImage(source: src, imageQuality: 70, maxWidth: 1600);
    if (f != null) setState(() => _photo = f);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Proof of Delivery for ${widget.order.id}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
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
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.green.shade600, foregroundColor: Colors.white),
            onPressed: _photo == null ? null : () => Navigator.pop(context, _photo!.path),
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

class PostponeResult {
  final DateTime date;
  final String time;
  PostponeResult(this.date, this.time);
}

/// Native date + time pickers. Returns null if cancelled.
Future<PostponeResult?> showPostponeDialog(BuildContext context, Order order) async {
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
  if (time == null || !context.mounted) return null;
  return PostponeResult(date, time.format(context));
}
