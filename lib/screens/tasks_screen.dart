import 'package:flutter/material.dart';
import '../widgets/skeleton.dart';
import 'package:provider/provider.dart';
import '../models/order.dart';
import '../state/orders_provider.dart';
import '../state/duty_provider.dart';
import '../services/location_service.dart';
import '../widgets/task_card.dart';
import '../widgets/ezzy_logo.dart';
import '../widgets/notification_bell.dart';
import '../theme.dart';
import 'report_screen.dart';

/// The Tasks tab: assigned / completed order lists plus the daily report.
/// This is the former single-screen dashboard body, now a tab inside the shell
/// (the on-duty switch and sync indicator live here; nav + lifecycle moved to
/// [HomeShell]).
class TasksScreen extends StatelessWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ordersP = context.watch<OrdersProvider>();
    final duty = context.watch<DutyProvider>();

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Row(children: [
            Icon(Icons.local_shipping, color: EzzyColors.gold),
            SizedBox(width: 8),
            Text('My Tasks', style: TextStyle(fontWeight: FontWeight.bold)),
          ]),
          actions: [
            _DutySwitch(duty: duty),
            if (ordersP.pendingCount > 0)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ActionChip(
                  avatar: const Icon(Icons.cloud_upload, size: 18),
                  label: Text('${ordersP.pendingCount}'),
                  tooltip: 'Changes waiting to sync. Tap to retry.',
                  onPressed: ordersP.fetch,
                ),
              ),
            const NotificationBell(),
            const SizedBox(width: 4),
          ],
          bottom: const TabBar(
            tabs: [Tab(text: 'Assigned'), Tab(text: 'Completed'), Tab(text: 'Report')],
          ),
        ),
        body: _bodyOrStatus(context, ordersP),
      ),
    );
  }

  Widget _bodyOrStatus(BuildContext context, OrdersProvider ordersP) {
    if (ordersP.isLoading && ordersP.orders.isEmpty) {
      return const SkeletonPage();
    }
    if (ordersP.error != null && ordersP.orders.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(ordersP.error!, style: const TextStyle(color: EzzyColors.danger)),
          TextButton(onPressed: ordersP.fetch, child: const Text('Retry')),
        ]),
      );
    }
    return TabBarView(children: [
      _OrderList(orders: ordersP.assigned, onRefresh: ordersP.fetch),
      _OrderList(orders: ordersP.completed, onRefresh: ordersP.fetch),
      RefreshIndicator(onRefresh: ordersP.fetch, child: ReportScreen(orders: ordersP.completed)),
    ]);
  }
}

class _OrderList extends StatelessWidget {
  const _OrderList({required this.orders, required this.onRefresh});
  final List<Order> orders;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: orders.isEmpty
          ? ListView(children: const [
              SizedBox(height: 120),
              Center(child: Text('No orders to display for this filter.',
                  style: TextStyle(color: EzzyColors.grey500))),
            ])
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: orders.length + 1,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) => i == orders.length ? const _Footer() : TaskCard(order: orders[i]),
            ),
    );
  }
}

class _DutySwitch extends StatelessWidget {
  const _DutySwitch({required this.duty});
  final DutyProvider duty;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: duty.onDuty ? 'On duty: sharing location' : 'Off duty',
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(duty.onDuty ? Icons.gps_fixed : Icons.gps_off, size: 18,
            color: duty.onDuty ? EzzyColors.success : EzzyColors.grey400),
        Switch(
          value: duty.onDuty,
          onChanged: (v) async {
            await duty.setOnDuty(v);
            if (!context.mounted || !v || duty.onDuty) return;
            final msg = duty.state == LocationState.servicesDisabled
                ? 'Turn on location (GPS) to go on duty.'
                : 'Location permission is needed to go on duty.';
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(msg),
              action: SnackBarAction(label: 'Settings', onPressed: LocationService.openSettings),
            ));
          },
        ),
      ]),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Column(children: [
          EzzyLogo(size: 32),
          SizedBox(height: 6),
          Text('EZZY Delivery | WAY WISHES REACH YOU',
              style: TextStyle(fontSize: 11, color: EzzyColors.grey400)),
        ]),
      );
}
