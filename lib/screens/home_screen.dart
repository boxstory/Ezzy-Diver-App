import 'package:material_ui/material_ui.dart';
import '../widgets/motion.dart';
import 'package:provider/provider.dart';
import '../models/driver_document.dart';
import '../models/driver_stats.dart';
import '../models/driver_work.dart';
import '../state/home_provider.dart';
import '../state/profile_provider.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/fmt.dart';
import '../widgets/notice_bar.dart';
import '../widgets/notification_bell.dart';
import '../widgets/skeleton.dart';
import '../widgets/task_widgets.dart';
import 'cod_reconcile_screen.dart';
import 'earnings_screen.dart';
import 'hub_batches_screen.dart';
import 'vehicles_documents_screen.dart';

/// Home tab: greeting, wallet hero, today's deliveries, this-week performance
/// and a short recent-activity list. Mirrors the PWA home dashboard.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.onSeeParcels});

  /// Opens the Tasks tab, where the parcels to bring back are listed.
  final VoidCallback? onSeeParcels;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.read<HomeProvider>().stats == null) _reload();
      _loadProfile();
    });
  }

  /// For the greeting; without it the driver sees his sign-in name.
  void _loadProfile() {
    final profile = context.read<ProfileProvider?>();
    if (profile != null && profile.profile == null) profile.load();
  }

  /// After a start without a connection the profile is still missing too.
  Future<void> _reload() {
    _loadProfile();
    return context.read<HomeProvider>().load();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<HomeProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.local_shipping, color: EzzyColors.gold),
          SizedBox(width: 8),
          Flexible(
              child: Text('EZZYGO Delivery',
                  overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.bold))),
        ]),
        actions: const [NotificationBell(), SizedBox(width: 4)],
      ),
      body: RefreshIndicator(
        onRefresh: () {
          Haptics.light();
          return _reload();
        },
        child: _body(p),
      ),
    );
  }

  Future<void> _submitCash() async {
    final home = context.read<HomeProvider>();
    await Navigator.of(context).push(EzzyPageRoute(builder: (_) => const CodReconcileScreen()));
    if (mounted) home.load();
  }

  Widget _body(HomeProvider p) {
    if (p.isLoading && p.stats == null) {
      return const SkeletonPage(cards: 3);
    }
    if (p.error != null && p.stats == null) {
      return ListView(children: [
        const SizedBox(height: 120),
        FleetEmpty(
          icon: Icons.cloud_off,
          title: 'Could not load',
          text: p.error,
          action: FilledButton(onPressed: _reload, child: const Text('Retry')),
        ),
      ]);
    }
    final s = p.stats ?? const DriverStats();
    // The dashboard only knows the sign-in name; the profile has the real one.
    final fullName = context.watch<ProfileProvider?>()?.profile?.name.trim() ?? '';
    final name = fullName.isEmpty ? s.driverName : fullName.split(' ').first;
    return FadeInUp(
      child: SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
        for (final n in p.cash?.notices ?? const <DriverNotice>[])
          NoticeBar(n,
              nothingToSubmit: p.cash?.handin?.isEmpty ?? false,
              onAction: n.isParcels ? () => widget.onSeeParcels?.call() : _submitCash),
        for (final d in context.watch<ProfileProvider?>()?.profile?.documents ?? const <DriverDocument>[])
          if (documentExpiryBadge(d.expiryDate) != null) _documentBar(d),
        Text('Hello${name.isNotEmpty ? ', $name' : ''}',
            style: Theme.of(context).textTheme.headlineMedium!.copyWith(color: context.ez.textStrong)),
        const SizedBox(height: 4),
        Text("Here's your day at a glance.", style: TextStyle(color: context.ez.textMuted)),
        const SizedBox(height: 16),
        _wallet(s, p.ordersToSettle ?? 0),
        const SizedBox(height: 16),
        FleetCard(
          title: "Today's Deliveries",
          icon: Icons.local_shipping,
          child: Row(children: [
            Expanded(child: FleetStatTile(
                icon: Icons.inventory_2, tone: FleetTone.info, value: '${s.todayTotal}', label: 'Total')),
            Expanded(child: FleetStatTile(
                icon: Icons.check_circle, tone: FleetTone.success, value: '${s.todayCompleted}', label: 'Done')),
            Expanded(child: FleetStatTile(
                icon: Icons.directions_run, tone: FleetTone.warning, value: '${s.todayInProgress}', label: 'Active')),
            Expanded(child: FleetStatTile(
                icon: Icons.pending_actions, tone: FleetTone.neutral, value: '${s.todayPending}', label: 'Pending')),
          ]),
        ),
        const SizedBox(height: 16),
        FleetCard(
          title: 'This Week',
          icon: Icons.insights,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _mini('${s.finishedDeliveries}', 'Deliveries')),
            Expanded(child: _mini('${s.finishedSuccessRate.toStringAsFixed(0)}%', 'Success')),
            Expanded(child: _mini(rating5(s.customerRating).toStringAsFixed(1), 'Rating', icon: Icons.star)),
          ]),
        ),
        const SizedBox(height: 16),
        InkWell(
          borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
          // Hub pickups is delivery work, so it's locked off duty like Tasks/Scan:
          // the tap shows the "Go on duty" prompt instead of opening the screen.
          onTap: () {
            if (!requireOnDuty(context, what: 'open hub pickups')) return;
            Navigator.of(context).push(EzzyPageRoute(builder: (_) => const HubBatchesScreen()));
          },
          child: FleetCard(
            child: Row(children: [
              const FleetIconChip(Icons.warehouse, tone: FleetTone.info),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Hub pickups',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: context.ez.textStrong)),
                  const SizedBox(height: 2),
                  Text('Collect and deliver batched orders from the hub.',
                      style: TextStyle(color: context.ez.textMuted, fontSize: 12.5)),
                ]),
              ),
              Icon(Icons.chevron_right, color: context.ez.textFaint),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        FleetCard(
          title: 'Recent Activity',
          icon: Icons.history,
          action: TextButton(
            onPressed: () => Navigator.of(context).push(
                EzzyPageRoute(builder: (_) => const EarningsScreen())),
            child: const Text('Earnings'),
          ),
          child: p.recent.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('No recent activity.', style: TextStyle(color: context.ez.textMuted)))
              : Column(children: [
                  for (final t in p.recent)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(t.typeDisplay,
                                style: TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 13.5, color: context.ez.textStrong)),
                            Text(dateTimeShort(t.createdAt),
                                style: TextStyle(fontSize: 11, color: context.ez.textFaint)),
                          ]),
                        ),
                        Text('${t.isOut ? '-' : '+'}${amount2(t.signedAmount.replaceFirst(RegExp('^[+-]'), ''))} QAR',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: t.isCustomerCash
                                    ? context.ez.textStrong
                                    : t.isOut
                                        ? EzzyColors.danger
                                        : EzzyColors.success)),
                      ]),
                    ),
                ]),
        ),
        const SizedBox(height: 24),
        ],
      ),
    ),
    );
  }

  /// A document that has expired or soon will: easy to miss inside Profile.
  Widget _documentBar(DriverDocument d) {
    final expired = documentExpiryBadge(d.expiryDate)!.tone == FleetTone.danger;
    final color = expired ? EzzyColors.danger : EzzyColors.warning;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
        onTap: () => Navigator.of(context)
            .push(EzzyPageRoute(builder: (_) => const VehiclesDocumentsScreen())),
        child: FleetCard(
          child: Row(children: [
            Icon(Icons.badge_outlined, color: color, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                  '${d.documentType ?? 'Document'} ${expired ? 'expired' : 'expires'} ${shortDate(d.expiryDate)}',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: context.ez.textStrong)),
            ),
            Icon(Icons.chevron_right, color: context.ez.textFaint),
          ]),
        ),
      ),
    );
  }

  Widget _mini(String value, String label, {IconData? icon}) {
    final valueStyle = TextStyle(
        fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: context.ez.textStrong);
    return MergeSemantics(
      child: Column(children: [
        if (icon != null)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 18, color: EzzyColors.gold),
            const SizedBox(width: 4),
            Text(value, style: valueStyle),
          ])
        else
          Text(value, style: valueStyle),
        const SizedBox(height: 2),
        Text(label,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: context.ez.textMuted)),
      ]),
    );
  }

  Widget _wallet(DriverStats s, int toSettle) => FleetWalletCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (toSettle > 0)
            Align(
              alignment: Alignment.centerRight,
              child: FleetBadge('$toSettle to settle', tone: FleetTone.warning),
            ),
          Row(children: [
            Expanded(child: _heroStat('COD In-Hand', s.codInHand)),
            Expanded(child: _heroStat('Wallet Available', s.availableCredit)),
          ]),
          const SizedBox(height: 14),
          _heroStat('Pending Earnings', s.pendingEarnings),
        ]),
      );

  Widget _heroStat(String label, String amount) => MergeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
          const SizedBox(height: 4),
          CountUp(
            double.tryParse(amount.trim()) ?? 0,
            builder: (_, v) => MoneyText(v.toStringAsFixed(2),
                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
          ),
        ]),
      );
}
