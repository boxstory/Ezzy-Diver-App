import 'package:material_ui/material_ui.dart';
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

/// The PWA's compact ZONE | ST | BLDG number plate used on task cards.
class ZonePlate extends StatelessWidget {
  const ZonePlate(this.place, {super.key});
  final Place place;

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    final line = ez.isDark ? ez.surfaceBorder : EzzyColors.navy;
    Widget cell(String tag, String? value, {bool first = false}) => Container(
          constraints: const BoxConstraints(minWidth: 40),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: first ? null : BoxDecoration(border: Border(left: BorderSide(color: ez.surfaceBorder))),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tag,
                style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: ez.textMuted)),
            Text(value ?? '\u2014',
                style: TextStyle(
                    fontSize: 16,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    color: value == null ? ez.textFaint : ez.textStrong)),
          ]),
        );
    return Container(
      decoration: BoxDecoration(
        color: ez.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: line, width: 1.3),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        cell('ZONE', place.zone, first: true),
        cell('ST', place.street),
        cell('BLDG', place.building),
        if (place.unit != null) cell('UNIT', place.unit),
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
      return const FleetBadge('Exact', tone: FleetTone.success);
    case 'by_driver':
      return const FleetBadge('By Driver', tone: FleetTone.success);
    case 'street':
      return const FleetBadge('Street', tone: FleetTone.info);
    case 'landmark':
      return const FleetBadge('Landmark', tone: FleetTone.info);
    case 'geocoded':
      return const FleetBadge('Geocoded', tone: FleetTone.info);
    case 'zone_center':
      return const FleetBadge('Zone Ctr', tone: FleetTone.warning);
    case 'ai_estimate':
      return const FleetBadge('AI Est.', tone: FleetTone.warning);
    case 'by_customer':
      return const FleetBadge('By Client', tone: FleetTone.neutral);
    default:
      return null;
  }
}
