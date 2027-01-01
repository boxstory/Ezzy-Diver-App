import 'package:material_ui/material_ui.dart';

import '../models/driver_work.dart';
import '../theme.dart';
import 'fleet/fleet_widgets.dart';

/// All the parcels to bring back as one bubble: how many there are, how many the
/// driver has still to hand in, and how many of those are late.
class ReturnsBubble extends StatelessWidget {
  const ReturnsBubble({super.key, required this.parcels, required this.open, this.found, this.onTap});

  /// Every parcel on the driver's list, also those a search leaves out.
  final List<ParcelReturn> parcels;
  final bool open;

  /// How many of [parcels] the search finds; null when there is no search.
  final int? found;

  /// Null while a search keeps the bubble open.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    final total = parcels.length;
    final left = parcels.where((p) => !p.handedIn);
    final late = left.where((p) => p.overdue).length;
    final handedIn = total - left.length;
    final otherReasons = parcels.any((p) => p.reason == 'cancelled' || p.reason == 'returned');
    final color = late > 0
        ? EzzyColors.danger
        : left.isEmpty
            ? EzzyColors.info
            : EzzyColors.warning;
    final radius = BorderRadius.circular(EzzyColors.radiusMd);

    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        expanded: open,
        child: Material(
          color: ez.surface,
          shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: color, width: 1.5)),
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Icon(Icons.assignment_return, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(otherReasons ? 'Parcels to return' : 'Failed returns',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: ez.textStrong)),
                    const SizedBox(height: 2),
                    Text(
                        left.isEmpty
                            ? 'All handed in. Waiting for staff to scan.'
                            : '${left.length} still to return${handedIn > 0 ? ' · $handedIn handed in' : ''}',
                        style: TextStyle(fontSize: 13, color: ez.textMuted)),
                    if (late > 0) ...[
                      const SizedBox(height: 6),
                      FleetBadge('$late overdue', tone: FleetTone.danger),
                    ],
                  ]),
                ),
                const SizedBox(width: 8),
                FleetBadge(found == null ? '$total' : '$found of $total',
                    tone: late > 0
                        ? FleetTone.danger
                        : left.isEmpty
                            ? FleetTone.info
                            : FleetTone.warning),
                if (onTap != null) Icon(open ? Icons.expand_less : Icons.expand_more, color: ez.textMuted),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
