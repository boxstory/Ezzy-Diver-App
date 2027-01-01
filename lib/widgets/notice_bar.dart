import 'package:material_ui/material_ui.dart';
import '../models/driver_work.dart';
import '../theme.dart';

/// A bar the driver must act on (cash to hand in, parcels to bring back), like
/// the PWA's: red when new orders are stopped, amber when it is a reminder.
class NoticeBar extends StatelessWidget {
  const NoticeBar(this.notice, {super.key, required this.onAction, this.nothingToSubmit = false});
  final DriverNotice notice;
  final VoidCallback onAction;

  /// All his cash is handed in: the bar then only leads to where he can see that.
  final bool nothingToSubmit;

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    final color = notice.urgent ? EzzyColors.danger : EzzyColors.warning;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: ez.surface,
        borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
        border: Border.all(color: ez.surfaceBorder),
        boxShadow: ez.shadow,
      ),
      child: Container(
        decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 4))),
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Icon(
              notice.isParcels
                  ? Icons.inventory_2
                  : notice.urgent
                      ? Icons.front_hand
                      : Icons.schedule,
              color: color,
              size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(notice.title,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: ez.textStrong)),
              if (notice.body.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(notice.body, style: TextStyle(fontSize: 12, color: ez.textMuted)),
              ],
            ]),
          ),
          const SizedBox(width: 12),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            onPressed: onAction,
            child: Text(notice.isParcels
                ? 'See parcels'
                : nothingToSubmit
                    ? 'View'
                    : 'Submit cash'),
          ),
        ]),
      ),
    );
  }
}
