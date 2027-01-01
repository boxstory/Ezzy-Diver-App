import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/order.dart';
import '../state/duty_provider.dart';
import '../state/orders_provider.dart';
import '../theme.dart';
import 'top_notice.dart';
import 'ai_parse_flow.dart';
import 'edit_loc_form.dart';
import 'fleet/fleet_widgets.dart';
import 'fmt.dart';
import 'task_card.dart';
import 'task_widgets.dart';
import 'zone_grid.dart';

/// Opens the full task detail + lifecycle actions in a bottom sheet.
///
/// `useRootNavigator: false` keeps the sheet inside the app's navigator
/// subtree, so its builder context still sees the app's `OrdersProvider` /
/// `DutyProvider` (the lifecycle handlers `context.read` them).
Future<void> showTaskDetail(BuildContext context, Order order) {
  // Off duty, delivery details stay closed: the sheet carries customer PII and
  // the lifecycle actions, which are locked until the driver goes on duty.
  if (!context.read<DutyProvider>().onDuty) {
    final duty = context.read<DutyProvider>();
    showTopNotice(context, 'Go on duty to open delivery details.',
        action: 'Go on duty',
        onAction: () => duty.setOnDuty(true),
        highlight: true,
        icon: Icons.gps_off);
    return Future.value();
  }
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
    final info = order.info;
    final pickup = order.pickupText;
    final dropoff = order.dropoffText;
    final n = order.itemCount;
    final hasPhone = order.recipientPhone != null && order.recipientPhone!.isNotEmpty;

    final details = ListView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(EzzyColors.cardPadding, 0, EzzyColors.cardPadding, 24),
      children: [
        // ── Order number, date, status and money, as the PWA sheet opens ─────
        Row(children: [
          TaskStatusLabel(order),
          const Spacer(),
          Text(taskDate(order), style: TextStyle(fontSize: 12.5, color: ez.textMuted)),
        ]),
        const SizedBox(height: 6),
        const MiniLabel('Task #'),
        SelectableText(order.displayNumber,
            style: TextStyle(
                fontFamily: 'monospace', fontSize: 15, fontWeight: FontWeight.w700, color: ez.textStrong)),
        if ((info?.seller ?? '').isNotEmpty) ...[
          const SizedBox(height: 6),
          const MiniLabel('Seller'),
          Text(info!.seller, style: TextStyle(fontWeight: FontWeight.w700, color: ez.textStrong)),
        ],
        if (info != null) ...[const SizedBox(height: 10), PaymentStrip(order)],
        if (legNotice(order) != null) ...[const SizedBox(height: 10), legNotice(order)!],
        const Divider(height: 24),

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
              onTap: () { if (requireOnDuty(context, what: 'call customers')) handleCallTap(context, order); },
            ),
            const SizedBox(width: 8),
            CircleAction(
              icon: Icons.chat,
              tone: FleetTone.success,
              tooltip: 'WhatsApp',
              onTap: () { if (requireOnDuty(context, what: 'message customers')) whatsappPhone(order.recipientPhone!); },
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
          if ([info?.zoneName, order.dropoffPlace!.area, info?.addressText].any((s) => (s ?? '').isNotEmpty)) ...[
            const SizedBox(height: 6),
            Text(
                {
                  for (final s in [info?.zoneName, order.dropoffPlace!.area, info?.addressText])
                    if ((s ?? '').isNotEmpty) s!,
                }.join(' \u00b7 '),
                style: TextStyle(fontSize: 13, color: ez.textMuted)),
          ],
          // Backend 409s finished orders and non-customer stops (return/collect legs): hide there.
          if (order.dropoffPlace!.isCustomer && !order.status.isCompleted)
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
          // Finished orders already show the COD at the top: nothing is left to collect.
          if (order.collect != null && !order.status.isCompleted)
            FleetBadge('Collect ${qar(order.collect!.amount)}', tone: FleetTone.warning),
        ]),
        for (final i in order.items)
          Padding(
            padding: const EdgeInsets.only(left: 22, top: 4),
            child: Text('${i.quantity} x ${i.name}', style: TextStyle(fontSize: 13, color: ez.textStrong)),
          ),
        if (info?.orderNote != null) ...[
          const SizedBox(height: 10),
          CalloutBlock(
            color: EzzyColors.warning,
            title: 'Order note',
            child: Text(info!.orderNote!, style: TextStyle(fontSize: 13, color: ez.textStrong)),
          ),
        ],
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
          const MiniLabel('From office'),
          const SizedBox(height: 4),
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
      ],
    );
    return Column(children: [
      Expanded(child: details),
      // Pinned: the driver must never have to scroll to finish a job.
      if (order.status.isActive)
        DecoratedBox(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: ez.surfaceBorder))),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(EzzyColors.cardPadding, 10, EzzyColors.cardPadding, 12),
              child: _actions(context, order),
            ),
          ),
        ),
    ]);
  }

  Widget _actions(BuildContext context, Order order) {
    // An assigned job is accepted first, as in the PWA.
    if (order.needsAccept) return SizedBox(width: double.infinity, child: AcceptButton(order));
    // Postponed orders can be resumed, too (the web version left them stuck).
    return Row(children: [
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
    ]);
  }
}
