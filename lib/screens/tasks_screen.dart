import 'package:material_ui/material_ui.dart';
import '../widgets/skeleton.dart';
import 'package:provider/provider.dart';
import '../models/driver_work.dart';
import '../models/order.dart';
import '../models/task_filter.dart';
import '../state/orders_provider.dart';
import '../widgets/open_job_card.dart';
import '../widgets/parcel_return_card.dart';
import '../widgets/returns_bubble.dart';
import '../widgets/task_card.dart';
import '../widgets/task_filter_bar.dart';
import '../widgets/ezzy_logo.dart';
import '../widgets/notification_bell.dart';
import '../theme.dart';
import 'report_screen.dart';
import 'scan_screen.dart';

/// The Tasks tab, split like the driver PWA: New, Assigned, Active, History.
/// The daily report opens from the app bar. (Nav and lifecycle live in
/// [HomeShell]; the sync indicator lives here, and the on-duty switch is on Profile.)
class TasksScreen extends StatelessWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ordersP = context.watch<OrdersProvider>();
    String count(String name, int n) => n == 0 ? name : '$name ($n)';

    return DefaultTabController(
      length: 4,
      initialIndex: 2, // Active
      child: Scaffold(
        appBar: AppBar(
          title: const Row(children: [
            Icon(Icons.local_shipping, color: EzzyColors.gold),
            SizedBox(width: 8),
            Flexible(
                child: Text('My Tasks', overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.bold))),
          ]),
          actions: [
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
            IconButton(
              tooltip: 'Daily report',
              icon: const Icon(Icons.summarize_outlined),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Daily report')),
                  body: ReportScreen(orders: ordersP.completed),
                ),
              )),
            ),
            const NotificationBell(),
            const SizedBox(width: 4),
          ],
          bottom: TabBar(
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
            tabs: [
              Tab(text: count('New', ordersP.openJobs.length)),
              Tab(text: count('Assigned', ordersP.toAccept.length)),
              Tab(text: count('Active', ordersP.inHand.length + ordersP.toReturn.length)),
              const Tab(text: 'History'),
            ],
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
    if (!ordersP.offline) return _tabs(ordersP);
    final n = ordersP.pendingCount;
    return Column(children: [
      Material(
        color: EzzyColors.warningLight,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
          child: Row(children: [
            const Icon(Icons.cloud_off, size: 18, color: EzzyColors.warning),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                  n == 0
                      ? 'No connection. This list may be old.'
                      : 'No connection. $n change${n == 1 ? '' : 's'} saved, sent when you are back online.',
                  style: const TextStyle(color: EzzyColors.grey900, fontSize: 13)),
            ),
            TextButton(
              onPressed: ordersP.fetch,
              // The bar stays light in dark mode, where the theme's own link colour vanishes.
              style: TextButton.styleFrom(foregroundColor: EzzyColors.navy),
              child: const Text('Retry', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ),
      Expanded(child: _tabs(ordersP)),
    ]);
  }

  Widget _tabs(OrdersProvider ordersP) {
    final jobs = {for (final j in ordersP.openJobs) j.order.id: j};
    return TabBarView(children: [
      _TaskList(
        orders: [for (final j in ordersP.openJobs) j.order],
        scanLabel: 'Scan package to take',
        empty: 'No new jobs right now.',
        onRefresh: ordersP.fetch,
        cardFor: (o) => OpenJobCard(jobs[o.id]!, key: ValueKey(jobs[o.id]!.taskId)),
      ),
      _TaskList(
        orders: ordersP.toAccept,
        scanLabel: ordersP.toAccept.isEmpty ? null : 'Scan package to accept',
        empty: 'Nothing waiting for you to accept.',
        onRefresh: ordersP.fetch,
      ),
      _TaskList(
        orders: ordersP.inHand,
        returns: ordersP.toReturn,
        statuses: TaskFilter.activeStatuses,
        empty: 'No active tasks.',
        onRefresh: ordersP.fetch,
      ),
      _TaskList(
        orders: ordersP.completed,
        statuses: TaskFilter.historyStatuses,
        empty: 'No finished tasks in the last 30 days.',
        onRefresh: ordersP.fetch,
      ),
    ]);
  }
}

/// One tab: the filter bar above its cards. Each tab keeps its own filter.
class _TaskList extends StatefulWidget {
  const _TaskList({
    required this.orders,
    required this.empty,
    required this.onRefresh,
    this.returns = const [],
    this.statuses = const {},
    this.cardFor,
    this.scanLabel,
  });
  final List<Order> orders;
  final String empty;

  /// Parcels to bring back, in one bubble above the tasks. Only the search text
  /// filters them: the driver must not lose sight of them.
  final List<ParcelReturn> returns;
  final Map<String, String> statuses;
  final Future<void> Function() onRefresh;
  final Widget Function(Order)? cardFor;

  /// Text of the scan button above the cards; null for no button.
  final String? scanLabel;

  @override
  State<_TaskList> createState() => _TaskListState();
}

class _TaskListState extends State<_TaskList> with AutomaticKeepAliveClientMixin {
  TaskFilter _filter = const TaskFilter();
  bool _returnsOpen = false;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final shown = _filter.apply(widget.orders);
    final returns = _filter.applyToReturns(widget.returns);
    // A search shows the parcels it finds without another tap.
    final searching = _filter.query.trim().isNotEmpty;
    final returnsOpen = searching || _returnsOpen;
    final rows = <Widget Function()>[
      if (widget.scanLabel != null)
        () => OutlinedButton.icon(
              icon: const Icon(Icons.qr_code_scanner),
              label: Text(widget.scanLabel!),
              onPressed: () => scanAndShow(context),
            ),
      if (returns.isNotEmpty)
        () => ReturnsBubble(
              parcels: widget.returns,
              open: returnsOpen,
              found: searching ? returns.length : null,
              onTap: searching ? null : () => setState(() => _returnsOpen = !_returnsOpen),
            ),
      if (returnsOpen && returns.any((r) => !r.handedIn))
        () => OutlinedButton.icon(
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Scan parcel to hand in'),
              onPressed: () => scanToHandIn(context),
            ),
      if (returnsOpen)
        for (final r in returns) () => ParcelReturnCard(r, key: ValueKey('return-${r.id}')),
      for (final o in shown)
        () => widget.cardFor?.call(o) ?? TaskCard(key: ValueKey(o.id), order: o),
      if (shown.isEmpty && (returns.isEmpty || !searching))
        () => Padding(
              padding: const EdgeInsets.symmetric(vertical: 60),
              child: Text(_filter.isActive ? 'No tasks match this filter.' : widget.empty,
                  textAlign: TextAlign.center, style: TextStyle(color: context.ez.textMuted)),
            ),
      () => const _Footer(),
    ];
    return Column(children: [
      TaskFilterBar(
        filter: _filter,
        zones: TaskFilter.zonesIn(widget.orders),
        statuses: widget.statuses,
        onChanged: (f) => setState(() => _filter = f),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: widget.onRefresh,
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12),
            itemCount: rows.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, i) => rows[i](),
          ),
        ),
      ),
    ]);
  }
}


class _Footer extends StatelessWidget {
  const _Footer();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(children: [
          const EzzyLogo(size: 32),
          const SizedBox(height: 6),
          Text('EZZYGO Delivery | WAY WISHES REACH YOU',
              style: TextStyle(fontSize: 11, color: context.ez.textMuted)),
        ]),
      );
}
