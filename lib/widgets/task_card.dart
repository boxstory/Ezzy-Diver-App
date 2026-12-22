import 'package:flutter/material.dart';
import '../models/order.dart';
import '../theme.dart';
import 'fleet/fleet_widgets.dart';
import 'status_badge.dart';
import 'task_detail_sheet.dart';
import 'task_widgets.dart';
import 'zone_grid.dart';
import 'fmt.dart';

/// A delivery task summary: status + id header, customer with quick Call /
/// WhatsApp, a one-line address with the ZONE/ST/BLDG grid, and the collect
/// badge. Tapping opens the full detail + lifecycle actions in a bottom sheet.
class TaskCard extends StatelessWidget {
  const TaskCard({super.key, required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    final dropoff = '${order.address}, ${order.city}';
    final hasPhone = order.recipientPhone != null && order.recipientPhone!.isNotEmpty;
    final hasNote = order.note != null && order.note!.isNotEmpty;
    final completed = shortDate(order.completedAt);
    final dateLabel = completed.isNotEmpty ? completed : order.deliveryWindow.display();

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showTaskDetail(context, order),
        child: Padding(
          padding: const EdgeInsets.all(EzzyColors.cardPadding),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // ── Header: status pill + order id / date ───────────────────────
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              StatusBadge(status: order.status),
              const Spacer(),
              if (order.pendingSync)
                const Padding(
                  padding: EdgeInsets.only(right: 6, top: 1),
                  child: Tooltip(
                      message: 'Waiting to sync',
                      child: Icon(Icons.cloud_upload, size: 16, color: EzzyColors.warning)),
                ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(order.id,
                    style: TextStyle(
                        color: ez.textMuted, fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: 0.2)),
                if (dateLabel.isNotEmpty)
                  Text(dateLabel, style: TextStyle(color: ez.textFaint, fontSize: 11.5)),
              ]),
            ]),
            const SizedBox(height: 14),

            // ── Customer + quick contact ────────────────────────────────────
            Row(children: [
              const FleetIconChip(Icons.person, tone: FleetTone.neutral),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const MiniLabel('Customer'),
                  Text(order.recipientName,
                      style: Theme.of(context).textTheme.titleMedium!.copyWith(color: ez.textStrong)),
                ]),
              ),
              if (hasPhone) ...[
                CircleAction(
                  icon: Icons.call,
                  tone: FleetTone.info,
                  tooltip: 'Call customer',
                  onTap: () => handleCallTap(context, order),
                ),
                const SizedBox(width: 8),
                CircleAction(
                  icon: Icons.chat,
                  tone: FleetTone.success,
                  tooltip: 'WhatsApp',
                  onTap: () => whatsappPhone(order.recipientPhone!),
                ),
              ],
            ]),
            ContactSummaryLine(order.contact),
            const SizedBox(height: 12),

            // ── One-line address + zone grid ────────────────────────────────
            Row(children: [
              Icon(Icons.location_on, size: 16, color: ez.textFaint),
              const SizedBox(width: 6),
              Expanded(
                child: Text(dropoff,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5, color: ez.textMuted)),
              ),
              if (order.dropoffPlace != null && precisionChip(order.dropoffPlace!.precision) != null) ...[
                const SizedBox(width: 8),
                precisionChip(order.dropoffPlace!.precision)!,
              ],
            ]),
            if (order.dropoffPlace != null) ...[
              const SizedBox(height: 8),
              ZoneGrid(order.dropoffPlace!),
            ],

            // ── Collect badge + note indicator ──────────────────────────────
            if (order.collect != null || hasNote) ...[
              const SizedBox(height: 10),
              Row(children: [
                if (hasNote) ...[
                  const Icon(Icons.sticky_note_2, size: 16, color: EzzyColors.warning),
                  const SizedBox(width: 4),
                  Text('Note', style: TextStyle(fontSize: 12.5, color: ez.textMuted)),
                ],
                const Spacer(),
                if (order.collect != null)
                  FleetBadge('Collect ${qar(order.collect!.amount)}', tone: FleetTone.warning),
              ]),
            ],
          ]),
        ),
      ),
    );
  }
}
