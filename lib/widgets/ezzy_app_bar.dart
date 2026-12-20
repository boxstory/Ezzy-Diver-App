import 'package:flutter/material.dart';
import '../theme.dart';

/// Shared top bar across the shell: logo + title, optional screen actions,
/// a notification bell with an unread badge, and an optional refresh button.
class EzzyAppBar extends StatelessWidget implements PreferredSizeWidget {
  const EzzyAppBar({
    super.key,
    required this.title,
    this.unreadCount = 0,
    this.onBellTap,
    this.onRefresh,
    this.actions = const [],
    this.showLogo = true,
  });

  final String title;
  final int unreadCount;
  final VoidCallback? onBellTap;
  final VoidCallback? onRefresh;
  final List<Widget> actions;
  final bool showLogo;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      leading: showLogo
          ? Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Container(
                width: 32,
                height: 32,
                decoration:
                    BoxDecoration(color: EzzyColors.navy, borderRadius: BorderRadius.circular(EzzyColors.radiusSm)),
                alignment: Alignment.center,
                child: const Text('E',
                    style: TextStyle(color: EzzyColors.gold, fontWeight: FontWeight.w900, fontSize: 18)),
              ),
            )
          : null,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      actions: [
        ...actions,
        if (onRefresh != null)
          IconButton(icon: const Icon(Icons.refresh), tooltip: 'Refresh', onPressed: onRefresh),
        if (onBellTap != null)
          IconButton(
            tooltip: 'Notifications',
            onPressed: onBellTap,
            icon: Badge(
              isLabelVisible: unreadCount > 0,
              label: Text('$unreadCount'),
              backgroundColor: EzzyColors.danger,
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
        const SizedBox(width: 4),
      ],
    );
  }
}
