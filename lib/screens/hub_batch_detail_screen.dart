import 'package:flutter/material.dart';
import '../widgets/skeleton.dart';
import 'package:provider/provider.dart';
import '../models/hub_batch.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';
import '../state/hub_batches_provider.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/fmt.dart';
import '../widgets/task_widgets.dart';
import 'hub_batches_screen.dart' show statusChip;

/// The status progression after a batch is accepted.
const _flow = ['assigned', 'accepted', 'in_progress', 'arrived', 'collected', 'at_hub'];

String? _nextStatus(String current) {
  final i = _flow.indexOf(current);
  if (i < 0 || i >= _flow.length - 1) return null;
  return _flow[i + 1];
}

String _statusLabel(String s) => statusChip(s).label;

/// Detail for one hub batch: orders, notes, Accept (when assigned) and an
/// Advance-status action. Fetches full orders on demand.
class HubBatchDetailScreen extends StatefulWidget {
  const HubBatchDetailScreen({super.key, required this.id});
  final int id;
  @override
  State<HubBatchDetailScreen> createState() => _HubBatchDetailScreenState();
}

class _HubBatchDetailScreenState extends State<HubBatchDetailScreen> {
  late Future<HubBatch> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<ApiService>().getHubBatch(widget.id);
  }

  void _reload() => setState(() {
        _future = context.read<ApiService>().getHubBatch(widget.id);
      });

  Future<void> _accept() async {
    if (!requireOnDuty(context, what: 'accept a batch')) return;
    final ok = await context.read<HubBatchesProvider>().accept(widget.id);
    if (!mounted) return;
    _after(ok, 'Batch accepted');
  }

  Future<void> _advance(HubBatch b, String status) async {
    if (!requireOnDuty(context, what: 'update a batch')) return;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Mark as ${_statusLabel(status)}?'),
        content: Text(switch (status) {
          'collected' => 'Count the parcels first: this batch has ${b.orderCount}.',
          'at_hub' => 'Only after all ${b.orderCount} parcels are handed to the hub staff.',
          _ => 'You cannot go back a step.',
        }),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not yet')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yes')),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final newStatus = await context.read<HubBatchesProvider>().advance(widget.id, status);
    if (!mounted) return;
    // Trust the server's returned status for the confirmation, not the request.
    _after(newStatus != null, 'Marked as ${_statusLabel(newStatus ?? status)}');
  }

  void _after(bool ok, String okMsg) {
    final messenger = ScaffoldMessenger.of(context);
    if (ok) {
      _reload();
      messenger.showSnackBar(SnackBar(content: Text(okMsg)));
    } else {
      final err = context.read<HubBatchesProvider>().error;
      messenger.showSnackBar(SnackBar(content: Text(err ?? 'Could not update the batch.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<HubBatchesProvider>().isBusy;
    return Scaffold(
      appBar: AppBar(title: const Text('Batch')),
      body: FutureBuilder<HubBatch>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const SkeletonPage(cards: 2);
          }
          if (snap.hasError) {
            return FleetEmpty(
              icon: Icons.error_outline,
              title: 'Could not load',
              text: snap.error is ApiException ? (snap.error as ApiException).userMessage : null,
              action: FilledButton(onPressed: _reload, child: const Text('Retry')),
            );
          }
          final b = snap.data!;
          final chip = statusChip(b.status);
          final next = _nextStatus(b.status);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(b.batchNumber,
                        style: TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 18, color: context.ez.textStrong)),
                  ),
                  FleetBadge(chip.label, tone: chip.tone),
                ],
              ),
              const SizedBox(height: 12),
              FleetCard(
                title: 'Pickup',
                icon: Icons.warehouse,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (b.pickupLocationTitle != null) ...[
                      const Text('Collect from', style: TextStyle(color: EzzyColors.grey500, fontSize: 12)),
                      Text(b.pickupLocationTitle!,
                          style: TextStyle(fontWeight: FontWeight.w600, color: context.ez.textStrong)),
                      const SizedBox(height: 10),
                    ],
                    if (b.hubWarehouseName != null) ...[
                      const Text('Bring to', style: TextStyle(color: EzzyColors.grey500, fontSize: 12)),
                      Text(b.hubWarehouseName!,
                          style: TextStyle(fontWeight: FontWeight.w600, color: context.ez.textStrong)),
                    ],
                    if (b.hubWarehouseAddress != null) ...[
                      const SizedBox(height: 4),
                      Text(b.hubWarehouseAddress!,
                          style: const TextStyle(color: EzzyColors.grey500, fontSize: 13)),
                    ],
                    const SizedBox(height: 8),
                    Row(children: [
                      Icon(Icons.inventory_2, size: 16, color: context.ez.textFaint),
                      const SizedBox(width: 6),
                      Text('${b.orderCount} orders',
                          style: TextStyle(color: context.ez.textMuted, fontSize: 13)),
                      const Spacer(),
                      Text('${amount2(b.driverEarnings)} QAR',
                          style: const TextStyle(fontWeight: FontWeight.w700, color: EzzyColors.success)),
                    ]),
                    if (b.notes != null && b.notes!.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                            color: EzzyColors.warningLight, borderRadius: BorderRadius.circular(8)),
                        child: Row(children: [
                          const Icon(Icons.sticky_note_2, size: 16, color: EzzyColors.warning),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(b.notes!, style: const TextStyle(fontSize: 12.5, color: EzzyColors.grey900)),
                          ),
                        ]),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FleetCard(
                title: 'Orders',
                icon: Icons.list_alt,
                child: b.orders.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text('No orders listed.', style: TextStyle(color: EzzyColors.grey500)))
                    : Column(children: [
                        for (final o in b.orders)
                          FleetListItem(
                            icon: Icons.local_shipping,
                            title: o.customerName.isEmpty ? o.orderNumber : o.customerName,
                            subtitle: [o.orderNumber, o.customerAddress ?? '']
                                .where((e) => e.isNotEmpty)
                                .join(' · '),
                            trailing: ((double.tryParse(o.codAmount ?? '') ?? 0) > 0)
                                ? Text('${amount2(o.codAmount!)} QAR',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700, color: EzzyColors.warning))
                                : null,
                          ),
                      ]),
              ),
              const SizedBox(height: 20),
              if (b.status == 'assigned')
                FilledButton.icon(
                  onPressed: busy ? null : _accept,
                  icon: const Icon(Icons.check),
                  label: const Text('Accept batch'),
                )
              else if (next != null)
                FilledButton.icon(
                  onPressed: busy ? null : () => _advance(b, next),
                  icon: const Icon(Icons.arrow_forward),
                  label: Text('Mark as ${_statusLabel(next)}'),
                ),
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }
}
