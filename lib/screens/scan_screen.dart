import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/order.dart';
import '../state/orders_provider.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/notification_bell.dart';

/// Pickup scan tab. The native app has no camera-barcode dependency, so this
/// mirrors the PWA scanner's manual path: enter or pick an order code, look it
/// up in the live orders feed, and start the delivery from here. A found order
/// shows its details and the one action that applies to its current status.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Order? _lookup(OrdersProvider orders) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return null;
    for (final o in orders.orders) {
      if (o.id.toLowerCase() == q) return o;
    }
    for (final o in orders.orders) {
      if (o.id.toLowerCase().contains(q) ||
          o.recipientName.toLowerCase().contains(q)) {
        return o;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final orders = context.watch<OrdersProvider>();
    final match = _lookup(orders);
    final assigned = orders.assigned;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan'),
        actions: const [NotificationBell(), SizedBox(width: 4)],
      ),
      body: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FleetCard(
              title: 'Scan a pickup',
              icon: Icons.qr_code_scanner,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Enter an order code or recipient to look it up.',
                      style: TextStyle(color: EzzyColors.grey600, fontSize: 13.5)),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        textInputAction: TextInputAction.search,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.qr_code_2),
                          hintText: 'Order code or name',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (v) => setState(() => _query = v),
                        onSubmitted: (v) => setState(() => _query = v),
                      ),
                    ),
                    if (_query.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.clear),
                        tooltip: 'Clear',
                        onPressed: () => setState(() {
                          _controller.clear();
                          _query = '';
                        }),
                      ),
                  ]),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_query.trim().isNotEmpty)
              match == null
                  ? const FleetCard(
                      child: _EmptyResult(),
                    )
                  : _OrderResult(order: match),
            if (_query.trim().isEmpty) ...[
              const SectionHeader('Assigned pickups'),
              if (assigned.isEmpty)
                const FleetCard(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Text('No assigned orders right now.',
                        style: TextStyle(color: EzzyColors.grey500)),
                  ),
                )
              else
                FleetCard(
                  child: Column(children: [
                    for (final o in assigned)
                      FleetListItem(
                        icon: Icons.inventory_2,
                        title: o.recipientName.isEmpty ? o.id : o.recipientName,
                        subtitle: '${o.id} · ${o.status.label}',
                        onTap: () => setState(() {
                          _controller.text = o.id;
                          _query = o.id;
                        }),
                      ),
                  ]),
                ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _EmptyResult extends StatelessWidget {
  const _EmptyResult();
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Icon(Icons.search_off, color: EzzyColors.grey400),
          SizedBox(width: 10),
          Expanded(
            child: Text('No matching order in your list.',
                style: TextStyle(color: EzzyColors.grey600)),
          ),
        ]),
      );
}

class _OrderResult extends StatelessWidget {
  const _OrderResult({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final orders = context.read<OrdersProvider>();
    final cod = (order.codAmount ?? 0) > 0;
    return FleetCard(
      title: order.recipientName.isEmpty ? order.id : order.recipientName,
      icon: Icons.local_shipping,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            FleetBadge(order.status.label,
                tone: order.status == OrderStatus.inProgress ? FleetTone.info : FleetTone.neutral),
            const SizedBox(width: 8),
            if (cod) FleetBadge('COD ${order.codAmount} QR', tone: FleetTone.warning),
          ]),
          const SizedBox(height: 10),
          _row(Icons.tag, order.id),
          if (order.address.isNotEmpty) _row(Icons.place, order.address),
          if ((order.recipientPhone ?? '').isNotEmpty) _row(Icons.phone, order.recipientPhone!),
          const SizedBox(height: 12),
          if (order.status == OrderStatus.pending)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.play_arrow),
                label: const Text('Start delivery'),
                onPressed: () {
                  orders.start(order.id);
                  ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Started ${order.id}')));
                },
              ),
            )
          else if (order.status == OrderStatus.inProgress)
            const Text('On the road — finish it from the Tasks tab.',
                style: TextStyle(color: EzzyColors.info, fontWeight: FontWeight.w600))
          else
            Text('Status: ${order.status.label}',
                style: const TextStyle(color: EzzyColors.grey600)),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 16, color: EzzyColors.grey400),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5))),
        ]),
      );
}
