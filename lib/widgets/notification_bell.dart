import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../state/notifications_provider.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import '../screens/notifications_screen.dart';

/// AppBar bell with an unread badge, opening the Notifications screen.
/// Reads the shared [NotificationsProvider] so every screen's bell agrees.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  void _open(BuildContext context) => Navigator.of(context).push(
        EzzyPageRoute(builder: (_) => const NotificationsScreen()),
      );

  @override
  Widget build(BuildContext context) {
    final unread = context.watch<NotificationsProvider>().unreadCount;
    // One screen-reader node for the whole control, announcing the unread
    // count, instead of the icon and the badge number being read separately.
    return Semantics(
      container: true,
      button: true,
      label: unread > 0 ? 'Notifications, $unread unread' : 'Notifications',
      onTap: () => _open(context),
      child: ExcludeSemantics(
        child: Stack(
          alignment: Alignment.center,
          children: [
            IconButton(
              tooltip: 'Notifications',
              icon: const Icon(Icons.notifications_none),
              onPressed: () => _open(context),
            ),
            if (unread > 0)
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  constraints: const BoxConstraints(minWidth: 16),
                  decoration: BoxDecoration(
                    color: EzzyColors.danger,
                    borderRadius: BorderRadius.circular(EzzyColors.radiusFull),
                  ),
                  child: Text(
                    unread > 99 ? '99+' : '$unread',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
