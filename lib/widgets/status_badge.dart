import 'package:material_ui/material_ui.dart';
import '../models/order.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});
  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      OrderStatus.pending => (Colors.yellow.shade100, Colors.yellow.shade900),
      OrderStatus.inProgress => (Colors.blue.shade100, Colors.blue.shade800),
      OrderStatus.delivered => (Colors.green.shade100, Colors.green.shade800),
      OrderStatus.failed => (Colors.red.shade100, Colors.red.shade800),
      OrderStatus.postponed => (Colors.purple.shade100, Colors.purple.shade800),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(status.label,
          style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.2)),
    );
  }
}
