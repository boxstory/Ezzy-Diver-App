import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/order.dart';
import '../state/orders_provider.dart';
import '../theme.dart';
import 'ai_parse_flow.dart';
import 'edit_loc_form.dart';
import 'fleet/fleet_widgets.dart';
import 'fmt.dart';
import 'task_widgets.dart';
import 'zone_grid.dart';

/// Opens the full task detail + lifecycle actions in a bottom sheet.
///
/// `useRootNavigator: false` keeps the sheet inside the app's navigator
/// subtree, so its builder context still sees the app's `OrdersProvider` /
/// `DutyProvider` (the lifecycle handlers `context.read` them).
Future<void> showTaskDetail(BuildContext context, Order order) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: false,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (ctx, controller) => TaskDetailSheet(order: order, scrollController: controller),
    ),
  );
}

/// The full detail of a delivery task: pickup / customer / dropoff blocks with
/// quick Call / WhatsApp / Maps / Waze actions, the collect & note rows, and
/// the lifecycle action buttons.
class TaskDetailSheet extends StatelessWidget {
  const TaskDetailSheet({super.key, required this.order, this.scrollController});

  /// Initial handle only; the sheet renders the live order (same id) from
  /// [OrdersProvider] so button state tracks status changes in place.
  final Order order;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final live = context.watch<OrdersProvider>().orders.where((o) => o.id == this.order.id);
    if (live.isEmpty) {
      // The order left the list: close the sheet.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) Navigator.of(context).maybePop();
      });
      return const SizedBox.shrink();
    }
    final order = live.first;
    final ez = context.ez;
    final pickup = '${order.pickupAddress}, ${order.pickupCity}';
    final dropoff = '${order.address}, ${order.city}';
    final n = order.itemCount;
    final hasPhone = order.recipientPhone != null && order.recipientPhone!.isNotEmpty;

    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(EzzyColors.cardPadding, 0, EzzyColors.cardPadding, 24),
      children: [
        // ── Pickup (store) ──────────────────────────────────────────────────
        PartyRow(
          tone: FleetTone.info,
          icon: Icons.storefront,
          label: 'Pickup from',
          title: order.pickupStore != null && order.pickupStore!.name.isNotEmpty
              ? order.pickupStore!.name
              : (order.pickupAddress.isNotEmpty ? order.pickupAddress : pickup),
          subtitle: order.pickupWindow.display() == '-' ? null : 'Pickup ${order.pickupWindow.display()}',
          onMap: () => openTaskMap(pickup, order.pickupLocation),
        ),
        if (order.pickupStore != null && order.pickupStore!.name.isNotEmpty && order.pickupAddress.isNotEmpty) ...[
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 52),
            child: Text(pickup, style: TextStyle(fontSize: 12, color: ez.textMuted)),
          ),
        ],
        const SizedBox(height: 12),

        // ── Customer + quick contact ────────────────────────────────────────
        Row(children: [
          const FleetIconChip(Icons.person, tone: FleetTone.neutral),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const MiniLabel('Customer'),
              Text(order.recipientName,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: ez.textStrong)),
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

        // ── Deliver to ──────────────────────────────────────────────────────
        PartyRow(
          tone: FleetTone.success,
          icon: Icons.location_on,
          label: 'Deliver to',
          title: dropoff,
          subtitle: order.deliveryWindow.display() == '-' ? null : 'Delivery ${order.deliveryWindow.display()}',
          onMap: () => openTaskMap(dropoff, order.location),
        ),
        if (order.dropoffPlace != null) ...[
          const SizedBox(height: 8),
          if (precisionChip(order.dropoffPlace!.precision) != null) ...[
            Align(alignment: Alignment.centerLeft, child: precisionChip(order.dropoffPlace!.precision)!),
            const SizedBox(height: 6),
          ],
          ZoneGrid(order.dropoffPlace!),
          // Backend 409s non-customer stops (return/collect legs): hide there.
          if (order.dropoffPlace!.isCustomer)
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(spacing: 4, children: [
                TextButton.icon(
                  icon: const Icon(Icons.edit_location_alt, size: 18),
                  label: const Text('Edit Loc'),
                  onPressed: () => showEditLocForm(context, order),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: const Text('AI Parse'),
                  onPressed: () => showAiParseFlow(context, order),
                ),
              ]),
            ),
        ],
        if (order.location != null) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.alt_route, size: 18),
              label: const Text('Waze'),
              onPressed: () => wazeTo(order.location!),
            ),
          ),
        ],

        const SizedBox(height: 14),
        Divider(height: 1, color: ez.surfaceBorder),
        const SizedBox(height: 12),

        // ── Items + money ───────────────────────────────────────────────────
        Row(children: [
          Icon(Icons.inventory_2_outlined, size: 16, color: ez.textFaint),
          const SizedBox(width: 6),
          Text('$n item${n == 1 ? '' : 's'}', style: TextStyle(fontSize: 13, color: ez.textMuted)),
          const Spacer(),
          if (order.collect != null)
            FleetBadge('Collect ${qar(order.collect!.amount)}', tone: FleetTone.warning),
        ]),
        if (order.refund != null) ...[
          const SizedBox(height: 8),
          Row(children: [
            Icon(Icons.undo, size: 16, color: EzzyColors.info),
            const SizedBox(width: 6),
            Text('Refund ${qar(order.refund!.amount)}',
                style: const TextStyle(color: EzzyColors.info, fontWeight: FontWeight.w600, fontSize: 13)),
          ]),
        ],
        if (order.note != null && order.note!.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: ez.isDark ? EzzyColors.darkBorder : EzzyColors.warningLight,
              borderRadius: BorderRadius.circular(EzzyColors.radiusSm),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.sticky_note_2, size: 16, color: EzzyColors.warning),
              const SizedBox(width: 8),
              Expanded(
                child: Text(order.note!, style: TextStyle(fontSize: 12.5, color: ez.textStrong)),
              ),
            ]),
          ),
        ],

        // ── Navigate (active orders) ────────────────────────────────────────
        if (order.status.isActive) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.navigation, size: 18),
              label: Text(order.status == OrderStatus.inProgress ? 'Navigate to customer' : 'Navigate to pickup'),
              onPressed: () => order.status == OrderStatus.inProgress
                  ? navigateTask(dropoff, order.location)
                  : navigateTask(pickup, order.pickupLocation),
            ),
          ),
        ],

        if (order.failureReason != null) ...[
          const SizedBox(height: 8),
          CalloutBlock(
            color: EzzyColors.danger,
            title: 'Failure reason',
            child: Text(order.failureReason!, style: TextStyle(color: ez.textStrong, fontSize: 13)),
          ),
        ],
        if (order.proofOfDelivery != null) ...[
          const SizedBox(height: 10),
          const MiniLabel('Proof of delivery'),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(EzzyColors.radiusSm),
            child: SizedBox(height: 180, width: double.infinity, child: ProofImage(order)),
          ),
        ],

        // ── Lifecycle actions ───────────────────────────────────────────────
        // Postponed orders can be resumed, too (the web version left them stuck).
        if (order.status == OrderStatus.pending ||
            order.status == OrderStatus.inProgress ||
            order.status == OrderStatus.postponed) ...[
          const SizedBox(height: 14),
          Row(children: [
            if (order.status != OrderStatus.inProgress)
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.play_circle),
                  label: const Text('Start Delivery'),
                  onPressed: () => taskStart(context, order),
                ),
              ),
            if (order.status == OrderStatus.inProgress) ...[
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.green.shade600, foregroundColor: Colors.white),
                  icon: const Icon(Icons.check_circle),
                  label: const Text('Delivered'),
                  onPressed: () => taskDeliver(context, order),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.red.shade600, foregroundColor: Colors.white),
                  icon: const Icon(Icons.cancel),
                  label: const Text('Failed'),
                  onPressed: () => taskFail(context, order),
                ),
              ),
            ],
            if (order.status != OrderStatus.postponed) ...[
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Postpone Delivery',
                icon: const Icon(Icons.calendar_month),
                onPressed: () => taskPostpone(context, order),
              ),
            ],
          ]),
        ],
      ],
    );
  }
}
