import 'package:flutter/material.dart';
import '../../theme.dart';

/// Semantic tone → (foreground, light background) from the PWA palette.
enum FleetTone { primary, success, warning, danger, info, neutral }

({Color fg, Color bg}) _tone(FleetTone t) => switch (t) {
      FleetTone.success => (fg: EzzyColors.success, bg: EzzyColors.successLight),
      FleetTone.warning => (fg: EzzyColors.warning, bg: EzzyColors.warningLight),
      FleetTone.danger => (fg: EzzyColors.danger, bg: EzzyColors.dangerLight),
      FleetTone.info => (fg: EzzyColors.info, bg: EzzyColors.infoLight),
      FleetTone.neutral => (fg: EzzyColors.grey600, bg: EzzyColors.grey100),
      FleetTone.primary => (fg: EzzyColors.navy, bg: Color(0x14001F3F)),
    };

/// A rounded icon chip used across tiles and list rows.
class FleetIconChip extends StatelessWidget {
  const FleetIconChip(this.icon, {super.key, this.tone = FleetTone.primary, this.size = 40});
  final IconData icon;
  final FleetTone tone;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = _tone(tone);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(EzzyColors.radiusSm)),
      child: Icon(icon, color: c.fg, size: size * 0.5),
    );
  }
}

/// White card with an optional header (icon + title + action) and a body.
class FleetCard extends StatelessWidget {
  const FleetCard({super.key, this.title, this.icon, this.action, required this.child, this.padding});
  final String? title;
  final IconData? icon;
  final Widget? action;
  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
        border: Border.all(color: EzzyColors.border),
      ),
      padding: padding ?? const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Row(
              children: [
                if (icon != null) ...[Icon(icon, size: 18, color: EzzyColors.navy), const SizedBox(width: 8)],
                Expanded(
                  child: Text(title!,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: EzzyColors.navy)),
                ),
                if (action != null) action!,
              ],
            ),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
  }
}

/// A stat tile: icon chip over a big value + small label.
class FleetStatTile extends StatelessWidget {
  const FleetStatTile(
      {super.key, required this.icon, required this.value, required this.label, this.tone = FleetTone.info});
  final IconData icon;
  final String value;
  final String label;
  final FleetTone tone;
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FleetIconChip(icon, tone: tone, size: 36),
        const SizedBox(height: 10),
        Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: EzzyColors.navy)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 12, color: EzzyColors.grey500)),
      ],
    );
  }
}

/// A light-background text pill.
class FleetBadge extends StatelessWidget {
  const FleetBadge(this.text, {super.key, this.tone = FleetTone.neutral});
  final String text;
  final FleetTone tone;
  @override
  Widget build(BuildContext context) {
    final c = _tone(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(EzzyColors.radiusFull)),
      child: Text(text, style: TextStyle(color: c.fg, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/// A tappable list row: icon chip / title+subtitle / trailing.
class FleetListItem extends StatelessWidget {
  const FleetListItem({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.tone = FleetTone.primary,
    this.trailing,
    this.onTap,
    this.highlighted = false,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final FleetTone tone;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(EzzyColors.radiusSm),
      child: Container(
        color: highlighted ? const Color(0xFFFFFBEA) : null,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            FleetIconChip(icon, tone: tone),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontWeight: highlighted ? FontWeight.w800 : FontWeight.w600,
                          fontSize: 14,
                          color: EzzyColors.grey900)),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: const TextStyle(fontSize: 12.5, color: EzzyColors.grey500)),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing!
            else if (onTap != null) const Icon(Icons.chevron_right, color: EzzyColors.grey400),
          ],
        ),
      ),
    );
  }
}

/// The navy wallet hero card (gradient + optional gold glow).
class FleetWalletCard extends StatelessWidget {
  const FleetWalletCard({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [EzzyColors.navy, EzzyColors.navyGradient],
        ),
      ),
      child: child,
    );
  }
}

/// Centered empty state: big circular icon + title + text + optional action.
class FleetEmpty extends StatelessWidget {
  const FleetEmpty({super.key, required this.icon, required this.title, this.text, this.action});
  final IconData icon;
  final String title;
  final String? text;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(color: EzzyColors.grey100, shape: BoxShape.circle),
              child: Icon(icon, size: 32, color: EzzyColors.grey400),
            ),
            const SizedBox(height: 16),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: EzzyColors.navy)),
            if (text != null) ...[
              const SizedBox(height: 6),
              Text(text!, textAlign: TextAlign.center, style: const TextStyle(color: EzzyColors.grey500)),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

/// A small all-caps section label.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
        child: Text(title.toUpperCase(),
            style: const TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: EzzyColors.grey500)),
      );
}
