import 'package:flutter/material.dart';
import '../widgets/motion.dart';
import '../widgets/skeleton.dart';
import 'package:provider/provider.dart';
import '../models/hub_batch.dart';
import '../services/api_service.dart';
import '../state/hub_batches_provider.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/fmt.dart';
import 'hub_batch_detail_screen.dart';

/// Lists the driver's hub pickup batches. Tapping one opens its detail.
class HubBatchesScreen extends StatelessWidget {
  const HubBatchesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (ctx) => HubBatchesProvider(ctx.read<ApiService>())..load(),
      child: const _HubBatchesView(),
    );
  }
}

/// Human label + tone for a batch status.
({String label, FleetTone tone}) statusChip(String status) => switch (status) {
      'assigned' => (label: 'Assigned', tone: FleetTone.warning),
      'accepted' => (label: 'Accepted', tone: FleetTone.info),
      'in_progress' => (label: 'In progress', tone: FleetTone.info),
      'arrived' => (label: 'Arrived', tone: FleetTone.info),
      'collected' => (label: 'Collected', tone: FleetTone.primary),
      'at_hub' => (label: 'At hub', tone: FleetTone.success),
      _ => (label: status, tone: FleetTone.neutral),
    };

class _HubBatchesView extends StatelessWidget {
  const _HubBatchesView();

  @override
  Widget build(BuildContext context) {
    final p = context.watch<HubBatchesProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Hub Pickups')),
      body: p.isLoading && p.batches.isEmpty
          ? const SkeletonPage()
          : p.error != null && p.batches.isEmpty
              ? FleetEmpty(
                  icon: Icons.error_outline,
                  title: 'Could not load',
                  text: p.error,
                  action: FilledButton(onPressed: p.load, child: const Text('Retry')),
                )
              : p.batches.isEmpty
                  ? const FleetEmpty(
                      icon: Icons.inventory_2,
                      title: 'No hub batches',
                      text: 'You have no pickup batches assigned right now.',
                    )
                  : RefreshIndicator(
                      onRefresh: p.load,
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          for (final b in p.batches) ...[
                            _BatchCard(b: b, provider: p),
                            const SizedBox(height: 12),
                          ],
                        ],
                      ),
                    ),
    );
  }
}

class _BatchCard extends StatelessWidget {
  const _BatchCard({required this.b, required this.provider});
  final HubBatch b;
  final HubBatchesProvider provider;

  @override
  Widget build(BuildContext context) {
    final chip = statusChip(b.status);
    return InkWell(
      borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
      onTap: () => Navigator.of(context).push(EzzyPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
          value: provider,
          child: HubBatchDetailScreen(id: b.id),
        ),
      )),
      child: FleetCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(b.batchNumber,
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: context.ez.textStrong)),
                ),
                FleetBadge(chip.label, tone: chip.tone),
              ],
            ),
            const SizedBox(height: 8),
            if (b.pickupLocationTitle != null)
              Text('From ${b.pickupLocationTitle}',
                  style: TextStyle(fontWeight: FontWeight.w600, color: context.ez.textStrong, fontSize: 13)),
            if (b.hubWarehouseName != null)
              Text('To ${b.hubWarehouseName}', style: const TextStyle(color: EzzyColors.grey600, fontSize: 13)),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.inventory_2, size: 16, color: EzzyColors.grey500),
                const SizedBox(width: 6),
                Text('${b.orderCount} orders', style: const TextStyle(color: EzzyColors.grey600, fontSize: 13)),
                const Spacer(),
                Text('${amount2(b.driverEarnings)} QAR',
                    style: const TextStyle(fontWeight: FontWeight.w700, color: EzzyColors.success)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
