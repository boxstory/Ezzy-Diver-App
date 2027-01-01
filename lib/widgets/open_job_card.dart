import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/driver_work.dart';
import '../state/orders_provider.dart';
import 'task_card.dart';
import 'task_widgets.dart';

/// A job nobody is on yet, with the button to take it.
class OpenJobCard extends StatefulWidget {
  const OpenJobCard(this.job, {super.key});
  final OpenJob job;
  @override
  State<OpenJobCard> createState() => _OpenJobCardState();
}

class _OpenJobCardState extends State<OpenJobCard> {
  bool _busy = false;

  Future<void> _take() async {
    if (!requireOnDuty(context)) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final refused = await context.read<OrdersProvider>().takeJob(widget.job);
    messenger.showSnackBar(
        SnackBar(content: Text(refused ?? '${widget.job.order.displayNumber} is yours. It is now in Active.')));
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => TaskCard(
        order: widget.job.order,
        openable: false,
        actions: [
          FilledButton.icon(
            onPressed: _busy ? null : _take,
            icon: const Icon(Icons.add_task),
            label: Text(_busy ? 'Taking...' : 'Take this job'),
          ),
        ],
      );
}
