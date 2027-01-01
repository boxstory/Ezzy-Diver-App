import 'package:material_ui/material_ui.dart';
import '../widgets/skeleton.dart';
import 'package:provider/provider.dart';
import '../models/app_notification.dart';
import '../state/notifications_provider.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';

/// Notifications page (pushed from the header bell): All/Unread filter,
/// list with unread emphasis, tap-to-read, mark-all-read. Native port.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = context.read<NotificationsProvider>();
      if (p.items.isEmpty && !p.isLoading) p.load();
    });
  }

  ({IconData icon, FleetTone tone}) _style(String type) => switch (type) {
        'delivery_assigned' => (icon: Icons.local_shipping, tone: FleetTone.info),
        'cod_collected' => (icon: Icons.payments, tone: FleetTone.warning),
        'earnings_settled' => (icon: Icons.account_balance_wallet, tone: FleetTone.success),
        'order_comment' => (icon: Icons.comment, tone: FleetTone.info),
        'alert' => (icon: Icons.warning_amber_rounded, tone: FleetTone.danger),
        _ => (icon: Icons.notifications, tone: FleetTone.primary),
      };

  @override
  Widget build(BuildContext context) {
    final p = context.watch<NotificationsProvider>();
    // In the Unread view, drop items the moment they're marked read (optimistic)
    // rather than leaving them until the next reload.
    final visible = p.unreadOnly ? p.items.where((n) => !n.isRead).toList() : p.items;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (p.items.any((n) => !n.isRead))
            TextButton(
              onPressed: p.markAllRead,
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(children: [
              Text(
                p.unreadCount > 0 ? '${p.unreadCount} unread' : 'All caught up',
                style: TextStyle(
                    color: p.unreadCount > 0 ? EzzyColors.danger : context.ez.textMuted,
                    fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              ChoiceChip(
                label: const Text('All'),
                selected: !p.unreadOnly,
                onSelected: (_) => p.setUnreadOnly(false),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Unread'),
                selected: p.unreadOnly,
                onSelected: (_) => p.setUnreadOnly(true),
              ),
            ]),
          ),
          Expanded(
            child: p.isLoading && p.items.isEmpty
                ? const SkeletonPage()
                : p.error != null && p.items.isEmpty
                    ? Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(p.error!, style: const TextStyle(color: EzzyColors.danger)),
                          TextButton(onPressed: p.load, child: const Text('Retry')),
                        ]),
                      )
                    : RefreshIndicator(
                        onRefresh: p.load,
                        child: visible.isEmpty
                            ? ListView(children: const [
                                SizedBox(height: 80),
                                FleetEmpty(
                                    icon: Icons.notifications_off,
                                    title: 'No Notifications',
                                    text: 'You are all caught up!'),
                              ])
                            : ListView.separated(
                                padding: const EdgeInsets.all(16),
                                itemCount: visible.length,
                                separatorBuilder: (_, __) => const Divider(height: 1),
                                itemBuilder: (_, i) => _row(context, p, visible[i]),
                              ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, NotificationsProvider p, AppNotification n) {
    final st = _style(n.type);
    return FleetListItem(
      icon: st.icon,
      tone: st.tone,
      title: n.title,
      subtitle: n.message,
      highlighted: !n.isRead,
      trailing: n.isRead
          ? null
          : Container(
              width: 10, height: 10,
              decoration: BoxDecoration(color: context.ez.textStrong, shape: BoxShape.circle)),
      onTap: n.isRead ? null : () => p.markRead(n.id),
    );
  }
}
