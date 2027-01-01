import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/driver_work.dart';
import '../state/orders_provider.dart';
import '../theme.dart';
import 'fleet/fleet_widgets.dart';
import 'fmt.dart';
import 'task_widgets.dart';

/// Asks, then tells the office the parcel was given to the staff. Only their own
/// scan takes it off the driver's list, so this is never the last word.
Future<void> confirmHandIn(BuildContext context, ParcelReturn parcel) async {
  if (!requireOnDuty(context)) return;
  final messenger = ScaffoldMessenger.of(context);
  final orders = context.read<OrdersProvider>();
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Hand in this parcel?'),
      content: Text('${parcel.displayNumber}\n\nOnly tap Hand in after you have given it to the staff at '
          '${parcel.returnTo.isEmpty ? 'the store' : parcel.returnTo}. '
          'It stays on your list until they scan it.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not yet')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Hand in')),
      ],
    ),
  );
  if (yes != true) return;
  final refused = await orders.handIn(parcel);
  messenger.showSnackBar(SnackBar(content: Text(refused ?? 'Handed in. Waiting for staff to scan it.')));
}

/// A parcel the driver still holds and must bring back.
class ParcelReturnCard extends StatelessWidget {
  const ParcelReturnCard(this.parcel, {super.key});
  final ParcelReturn parcel;

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    final reason = switch (parcel.reason) {
      'cancelled' => 'Cancelled',
      'returned' => 'Returned to shipper',
      _ => 'Failed',
    };
    final who = [parcel.seller, parcel.recipient].where((s) => s.isNotEmpty).join(' - ');
    return FleetCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          FleetBadge(parcel.handedIn ? 'Handed in' : 'To return',
              tone: parcel.overdue
                  ? FleetTone.danger
                  : parcel.handedIn
                      ? FleetTone.info
                      : FleetTone.warning),
          const SizedBox(width: 8),
          Expanded(child: Text(reason, style: TextStyle(color: ez.textMuted, fontSize: 12.5))),
          Text(parcel.displayNumber, style: TextStyle(color: ez.textMuted, fontSize: 12.5)),
        ]),
        const SizedBox(height: 8),
        Text('Bring it to ${parcel.returnTo}',
            style: TextStyle(fontWeight: FontWeight.w700, color: ez.textStrong)),
        if (parcel.dueAt != null)
          Text('${parcel.overdue ? 'Overdue since' : 'Bring back by'} ${dateTimeShort(parcel.dueAt)}',
              style: TextStyle(fontSize: 13, color: parcel.overdue ? EzzyColors.danger : ez.textMuted)),
        if (who.isNotEmpty) Text(who, style: TextStyle(color: ez.textMuted, fontSize: 13)),
        const SizedBox(height: 10),
        if (parcel.handedIn)
          Row(children: [
            const Icon(Icons.hourglass_top, size: 18, color: EzzyColors.info),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Waiting for staff to scan it',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: ez.textStrong)),
            ),
          ])
        else
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => confirmHandIn(context, parcel),
              icon: const Icon(Icons.assignment_return),
              label: const Text('Hand in'),
            ),
          ),
      ]),
    );
  }
}
