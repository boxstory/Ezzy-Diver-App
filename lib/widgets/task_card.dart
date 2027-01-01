import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/order.dart';
import '../state/orders_provider.dart';
import '../theme.dart';
import 'fleet/fleet_widgets.dart';
import 'fmt.dart';
import 'task_detail_sheet.dart';
import 'task_widgets.dart';
import 'zone_grid.dart';

/// A delivery task laid out like the driver PWA's card: status and order number,
/// seller and customer with Call / WhatsApp, the pickup-to-drop-off route with
/// the zone plate, then the payment strip and the next action. Tapping opens the
/// full detail in a bottom sheet.
class TaskCard extends StatelessWidget {
  const TaskCard({super.key, required this.order, this.actions, this.openable = true});
  final Order order;

  /// Replaces the default Accept / Navigate / Start buttons.
  final List<Widget>? actions;

  /// False for a job the driver does not hold yet: there is no detail to open.
  final bool openable;

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    final phone = order.recipientPhone ?? '';
    final buttons = actions ?? _defaultActions(context);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: openable ? () => showTaskDetail(context, order) : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Header(order),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (legNotice(order) != null) ...[legNotice(order)!, const SizedBox(height: 10)],
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if ((order.info?.seller ?? '').isNotEmpty)
                      _iconLine(Icons.storefront, order.info!.seller, ez.textMuted,
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ez.textStrong)),
                    _iconLine(Icons.person, order.recipientName, ez.textMuted,
                        Theme.of(context).textTheme.titleMedium!.copyWith(color: ez.textStrong)),
                  ]),
                ),
                if (phone.isNotEmpty) ...[
                  _SquareAction(Icons.call, 'Call customer', ez.isDark ? EzzyColors.info : EzzyColors.navy,
                      () { if (requireOnDuty(context, what: 'call customers')) callPhone(phone); }),
                  const SizedBox(width: 8),
                  _SquareAction(Icons.chat, 'WhatsApp', EzzyColors.success,
                      () { if (requireOnDuty(context, what: 'message customers')) whatsappPhone(phone); }),
                ],
              ]),
              ContactSummaryLine(order.contact),
              const SizedBox(height: 10),
              TaskRoute(order),
              const SizedBox(height: 10),
              PaymentStrip(order),
              if (buttons.isNotEmpty) ...[
                const SizedBox(height: 10),
                Row(children: [
                  for (var i = 0; i < buttons.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: buttons[i]),
                  ],
                ]),
              ],
              // On the road: finish the job here, without opening it first.
              if (actions == null && order.status == OrderStatus.inProgress) ...[
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: Colors.green.shade600, foregroundColor: Colors.white),
                      icon: const Icon(Icons.check_circle, size: 18),
                      label: const Text('Delivered'),
                      onPressed: () => taskDeliver(context, order),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: Colors.red.shade600, foregroundColor: Colors.white),
                      icon: const Icon(Icons.cancel, size: 18),
                      label: const Text('Failed'),
                      onPressed: () => taskFail(context, order),
                    ),
                  ),
                ]),
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  List<Widget> _defaultActions(BuildContext context) {
    if (order.needsAccept) return [AcceptButton(order)];
    if (!order.status.isActive) return const [];
    return [
      OutlinedButton.icon(
        icon: const Icon(Icons.map, size: 18),
        label: const Text('Navigate'),
        onPressed: () => navigateTask(order.dropoffText, order.location),
      ),
      if (order.status != OrderStatus.inProgress)
        FilledButton.icon(
          icon: const Icon(Icons.play_arrow, size: 18),
          label: const Text('Start'),
          onPressed: () => taskStart(context, order),
        ),
    ];
  }
}

Widget _iconLine(IconData icon, String text, Color iconColor, TextStyle style) => Row(children: [
      Icon(icon, size: 15, color: iconColor),
      const SizedBox(width: 6),
      Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
    ]);

/// Status dot, order number and date.
class _Header extends StatelessWidget {
  const _Header(this.order);
  final Order order;

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    final speed = switch (order.info?.speed) {
      'On Demand' => const FleetBadge('Urgent', tone: FleetTone.danger),
      'Same Day' => const FleetBadge('Same Day', tone: FleetTone.info),
      _ => null,
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: ez.scaffold,
        border: Border(bottom: BorderSide(color: ez.surfaceBorder)),
      ),
      child: Row(children: [
        TaskStatusLabel(order),
        if (speed != null) ...[const SizedBox(width: 8), speed],
        const SizedBox(width: 8),
        Expanded(
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            if (order.pendingSync)
              const Padding(
                padding: EdgeInsets.only(right: 6),
                child: Tooltip(
                    message: 'Waiting to sync',
                    child: Icon(Icons.cloud_upload, size: 16, color: EzzyColors.warning)),
              ),
            Flexible(
              // Shrinks rather than cutting: drivers read the last digits.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(order.displayNumber,
                    style: TextStyle(
                        fontFamily: 'monospace', fontSize: 12.5, fontWeight: FontWeight.w700, color: ez.textStrong)),
              ),
            ),
            if (taskDate(order).isNotEmpty) ...[
              const SizedBox(width: 6),
              Text(taskDate(order), style: TextStyle(color: ez.textMuted, fontSize: 11.5)),
            ],
          ]),
        ),
      ]),
    );
  }
}

/// `Sep 21`: the job's own day, or the best date an older server gives.
String taskDate(Order o) {
  final d = o.status == OrderStatus.postponed
      ? o.deliveryWindow.start
      : (o.info?.date ?? o.completedAt ?? o.deliveryWindow.start);
  return d == null ? '' : DateFormat('MMM d').format(d.toLocal());
}

/// The coloured status word with its dot, worded as the PWA does.
class TaskStatusLabel extends StatelessWidget {
  const TaskStatusLabel(this.order, {super.key});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final label = order.statusLabel;
    final color = switch (order.status) {
      OrderStatus.delivered => label == 'Delivered' ? const Color(0xFF059669) : const Color(0xFFB45309),
      OrderStatus.failed => EzzyColors.danger,
      OrderStatus.postponed => const Color(0xFF7C3AED),
      OrderStatus.inProgress => label == 'Non Reachable' ? EzzyColors.danger : EzzyColors.info,
      OrderStatus.pending => const Color(0xFFB45309),
    };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 6),
      Text(label.toUpperCase(),
          style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.4)),
    ]);
  }
}

class _SquareAction extends StatelessWidget {
  const _SquareAction(this.icon, this.tooltip, this.color, this.onTap);
  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: color.withValues(alpha: 0.08),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(EzzyColors.radiusSm), side: BorderSide(color: color)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
              onTap: onTap, child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 20, color: color))),
        ),
      );
}

/// Pickup store above the drop-off, joined by a line. The drop-off shows the
/// zone plate, the zone and area names, the pin accuracy and the written address.
class TaskRoute extends StatelessWidget {
  const TaskRoute(this.order, {super.key});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    final place = order.dropoffPlace;
    final zoneName = order.info?.zoneName ?? '';
    final area = place?.area ?? '';
    final store = order.pickupStore?.name ?? '';
    final chip = precisionChip(place?.precision);
    final written = order.info?.addressText ?? '';
    // The area already stands beside the plate once the zone's name is known.
    final sub = written.isNotEmpty
        ? written
        : (place == null ? order.dropoffText : (zoneName.isEmpty ? area : ''));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: ez.scaffold, borderRadius: BorderRadius.circular(EzzyColors.radiusSm)),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Column(children: [
            const Icon(Icons.radio_button_checked, size: 17, color: EzzyColors.success),
            Expanded(child: Container(width: 1.5, color: ez.surfaceBorder)),
            const Icon(Icons.location_on, size: 19, color: EzzyColors.danger),
          ]),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(store.isNotEmpty ? store : (order.pickupText.isEmpty ? '\u2014' : order.pickupText),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: ez.textStrong)),
              const SizedBox(height: 8),
              if (place != null)
                Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  ZonePlate(place),
                  if (zoneName.isNotEmpty)
                    Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(zoneName,
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: ez.textStrong)),
                      if (place.isCustomer && area.isNotEmpty)
                        Text(area, style: TextStyle(fontSize: 11, color: ez.textMuted)),
                    ]),
                  if (chip != null) chip,
                ]),
              if (sub.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(sub,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: ez.textMuted)),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Online Paid or Collect (COD once finished: nothing left to collect), items, earnings and the note flags.
class PaymentStrip extends StatelessWidget {
  const PaymentStrip(this.order, {super.key});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final info = order.info;
    final n = order.itemCount;
    // `collect` is what the money flow uses; `due` covers finished jobs.
    final collect = order.collect?.amount ?? info?.due;
    return Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
      if (order.refund != null) FleetBadge('Pay customer ${qar(order.refund!.amount)}', tone: FleetTone.danger),
      if (info?.onlinePaid ?? false)
        const Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.check_circle, size: 15, color: Color(0xFF059669)),
          SizedBox(width: 4),
          Text('Online Paid', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF059669))),
        ])
      else if (order.status.isCompleted) ...[
        if ((double.tryParse(collect ?? '') ?? 0) > 0) FleetBadge('COD ${qar(collect!)}', tone: FleetTone.neutral),
      ] else if (collect != null)
        (double.tryParse(collect) ?? 0) > 0
            ? FleetBadge('Collect ${qar(collect)}', tone: FleetTone.warning)
            : const FleetBadge('Nothing to collect', tone: FleetTone.neutral),
      if (n > 0) _chip(context, Icons.inventory_2, '$n item${n == 1 ? '' : 's'}', FleetTone.neutral),
      if (info?.earnings != null)
        _chip(context, Icons.account_balance_wallet, qar(info!.earnings!), FleetTone.success),
      if (info?.orderNote != null) _chip(context, Icons.sticky_note_2, 'Note', FleetTone.warning),
      if ((order.note ?? '').isNotEmpty) _chip(context, Icons.message, 'Office', FleetTone.info),
    ]);
  }

  Widget _chip(BuildContext context, IconData icon, String text, FleetTone tone) {
    final color = switch (tone) {
      FleetTone.success => const Color(0xFF059669),
      FleetTone.warning => const Color(0xFFB45309),
      FleetTone.info => EzzyColors.info,
      _ => context.ez.textMuted,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(EzzyColors.radiusFull)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
      ]),
    );
  }
}

/// Warns when the trip is not a normal delivery to the buyer; null when it is.
Widget? legNotice(Order o) => switch (o.info?.leg) {
      'collect_from_customer' => const CalloutBlock(
          color: EzzyColors.warning,
          title: 'Collection: pick the goods up',
          child: Text('Collect from the customer and take the goods to the drop-off below.')),
      'return_to_client' => const CalloutBlock(
          color: EzzyColors.warning,
          title: 'Return: take it back to the client',
          child: Text('Collect from the hub and hand it to the shop. Nothing to collect on this trip.')),
      _ => null,
    };

/// Accepts a job the office assigned; shows the server's reason if refused.
class AcceptButton extends StatefulWidget {
  const AcceptButton(this.order, {super.key});
  final Order order;
  @override
  State<AcceptButton> createState() => _AcceptButtonState();
}

class _AcceptButtonState extends State<AcceptButton> {
  bool _busy = false;

  Future<void> _accept() async {
    if (!requireOnDuty(context)) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final refused = await context.read<OrdersProvider>().acceptOrder(widget.order);
    messenger.showSnackBar(
        SnackBar(content: Text(refused ?? '${widget.order.displayNumber} accepted. It is now in Active.')));
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        onPressed: _busy ? null : _accept,
        icon: const Icon(Icons.check, size: 18),
        label: Text(_busy ? 'Accepting...' : 'Accept'),
      );
}
