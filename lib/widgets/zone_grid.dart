import 'package:flutter/material.dart';
import '../models/order.dart';
import '../theme.dart';
import 'fleet/fleet_widgets.dart';

/// PWA-style ZONE / ST / BLDG (+ UNIT when present) bordered cells.
class ZoneGrid extends StatelessWidget {
  const ZoneGrid(this.place, {super.key});
  final Place place;

  @override
  Widget build(BuildContext context) {
    final cells = <(String, String?)>[
      ('ZONE', place.zone),
      ('ST', place.street),
      ('BLDG', place.building),
      if (place.unit != null) ('UNIT', place.unit),
    ];
    return Row(children: [
      for (var i = 0; i < cells.length; i++) ...[
        if (i > 0) const SizedBox(width: 6),
        Expanded(child: _Cell(label: cells[i].$1, value: cells[i].$2)),
      ],
    ]);
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.label, required this.value});
  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: ez.surface,
        borderRadius: BorderRadius.circular(EzzyColors.radiusSm),
        border: Border.all(color: ez.surfaceBorder),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: ez.textFaint)),
        const SizedBox(height: 2),
        Text(value ?? '—',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ez.textStrong)),
      ]),
    );
  }
}

/// Maps a place precision code to a badge, or null when unknown/absent.
Widget? precisionChip(String? precision) {
  switch (precision) {
    case 'by_staff':
      return const FleetBadge('By Staff', tone: FleetTone.success);
    case 'exact':
    case 'by_driver':
      return const FleetBadge('Exact', tone: FleetTone.success);
    case 'street':
    case 'landmark':
      return const FleetBadge('Street', tone: FleetTone.info);
    case 'zone_center':
    case 'ai_estimate':
      return const FleetBadge('Zone est.', tone: FleetTone.warning);
    case 'by_customer':
      return const FleetBadge('By Customer', tone: FleetTone.neutral);
    default:
      return null;
  }
}
