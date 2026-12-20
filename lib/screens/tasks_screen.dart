import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/orders_provider.dart';
import '../theme.dart';
import '../widgets/task_card.dart';
import '../widgets/ezzy_logo.dart';
import 'report_screen.dart';

/// The Tasks tab body: an Assigned / Completed / Report sub-switch over the
/// orders list. Lifecycle (auto-refresh, duty, push) is owned by HomeShell.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});
  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  int _tab = 0; // 0 Assigned, 1 Completed, 2 Report

  @override
  Widget build(BuildContext context) {
    final ordersP = context.watch<OrdersProvider>();

    Widget body;
    if (ordersP.isLoading && ordersP.orders.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (ordersP.error != null && ordersP.orders.isEmpty) {
      body = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(ordersP.error!, style: const TextStyle(color: EzzyColors.danger)),
          TextButton(onPressed: ordersP.fetch, child: const Text('Retry')),
        ]),
      );
    } else if (_tab == 2) {
      body = ReportScreen(orders: ordersP.completed);
    } else {
      final list = _tab == 0 ? ordersP.assigned : ordersP.completed;
      body = RefreshIndicator(
        onRefresh: ordersP.fetch,
        child: list.isEmpty
            ? ListView(children: const [
                SizedBox(height: 120),
                Center(
                    child: Text('No orders to display for this filter.',
                        style: TextStyle(color: EzzyColors.grey500))),
              ])
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length + 1,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) => i == list.length ? const _Footer() : TaskCard(order: list[i]),
              ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Assigned'), icon: Icon(Icons.assignment, size: 18)),
              ButtonSegment(value: 1, label: Text('Completed'), icon: Icon(Icons.task_alt, size: 18)),
              ButtonSegment(value: 2, label: Text('Report'), icon: Icon(Icons.summarize, size: 18)),
            ],
            selected: {_tab},
            onSelectionChanged: (s) => setState(() => _tab = s.first),
            showSelectedIcon: false,
          ),
        ),
        Expanded(child: body),
      ],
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
