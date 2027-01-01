import 'package:material_ui/material_ui.dart';
import '../../theme.dart';

/// Semantic tone → (foreground, light background) from the PWA palette.
enum FleetTone { primary, success, warning, danger, info, neutral }

({Color fg, Color bg}) _tone(FleetTone t, bool isDark) {
  final (Color fg, Color lightBg) = switch (t) {
    FleetTone.success => (EzzyColors.success, EzzyColors.successLight),
    FleetTone.warning => (EzzyColors.warning, EzzyColors.warningLight),
    FleetTone.danger => (EzzyColors.danger, EzzyColors.dangerLight),
    FleetTone.info => (EzzyColors.info, EzzyColors.infoLight),
    FleetTone.neutral => (EzzyColors.grey600, EzzyColors.grey100),
    FleetTone.primary => (EzzyColors.navy, const Color(0x14001F3F)),
  };
  if (!isDark) return (fg: fg, bg: lightBg);
  // Dark: navy/neutral foregrounds vanish on dark chips — lift them; the bright
  // semantic hues read fine, so reuse them over a low-alpha tint of themselves.
  final dfg = switch (t) {
    FleetTone.primary => const Color(0xFFBFD3F0),
    FleetTone.neutral => EzzyColors.darkTextMuted,
    _ => fg,
  };
  return (fg: dfg, bg: dfg.withValues(alpha: 0.18));
}

/// A rounded icon chip used across tiles and list rows.
class FleetIconChip extends StatelessWidget {
  const FleetIconChip(this.icon, {super.key, this.tone = FleetTone.primary, this.size = 40});
  final IconData icon;
  final FleetTone tone;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = _tone(tone, context.ez.isDark);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(EzzyColors.radiusSm)),
      child: Icon(icon, color: c.fg, size: size * 0.5),
    );
  }
}

/// Card with an optional header (icon + title + action) and a body.
class FleetCard extends StatelessWidget {
  const FleetCard({super.key, this.title, this.icon, this.action, required this.child, this.padding});
  final String? title;
  final IconData? icon;
  final Widget? action;
  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: ez.surface,
        borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
        border: Border.all(color: ez.surfaceBorder),
        boxShadow: ez.shadow,
      ),
      padding: padding ?? const EdgeInsets.all(EzzyColors.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Row(
              children: [
                if (icon != null) ...[Icon(icon, size: 18, color: ez.textStrong), const SizedBox(width: 8)],
                Expanded(
                  child: Text(title!,
                      style: Theme.of(context).textTheme.titleSmall!.copyWith(color: ez.textStrong)),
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
    final ez = context.ez;
    // Merge so a screen reader announces "<value> <label>" as one unit.
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FleetIconChip(icon, tone: tone, size: 36),
          const SizedBox(height: 12),
          Text(value,
              style: Theme.of(context).textTheme.titleLarge!.copyWith(color: ez.textStrong)),
          const SizedBox(height: 3),
          Text(label,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: ez.textMuted)),
        ],
      ),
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
    final c = _tone(tone, context.ez.isDark);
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
    final ez = context.ez;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(EzzyColors.radiusSm),
      child: Container(
        color: highlighted ? ez.highlightBg : null,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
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
                          color: ez.textStrong)),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: TextStyle(fontSize: 12.5, color: ez.textMuted)),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing!
            else if (onTap != null) Icon(Icons.chevron_right, color: ez.textFaint),
          ],
        ),
      ),
    );
  }
}

/// The navy wallet hero card (gradient + optional gold glow). Intentionally
/// navy in both light and dark — it is the brand anchor.
class FleetWalletCard extends StatelessWidget {
  const FleetWalletCard({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final isDark = context.ez.isDark;
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [EzzyColors.navy, EzzyColors.navyGradient],
        ),
        boxShadow: [
          BoxShadow(
            color: EzzyColors.navy.withValues(alpha: isDark ? 0.45 : 0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Soft gold glow, top trailing edge — the sparing brand accent.
          // Directional so it mirrors to the leading edge under RTL.
          PositionedDirectional(
            top: -48,
            end: -36,
            child: Container(
              width: 168,
              height: 168,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    EzzyColors.gold.withValues(alpha: 0.2),
                    EzzyColors.gold.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Gold hairline across the top of the navy card.
              Container(height: 2, color: EzzyColors.gold),
              Padding(padding: const EdgeInsets.all(EzzyColors.space5), child: child),
            ],
          ),
        ],
      ),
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
    final ez = context.ez;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                  color: ez.isDark ? EzzyColors.darkBorder : EzzyColors.grey100, shape: BoxShape.circle),
              child: Icon(icon, size: 32, color: ez.textFaint),
            ),
            const SizedBox(height: 16),
            Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: ez.textStrong)),
            if (text != null) ...[
              const SizedBox(height: 6),
              Text(text!, textAlign: TextAlign.center, style: TextStyle(color: ez.textMuted)),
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
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
        child: Text(title.toUpperCase(),
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: context.ez.textMuted)),
      );
}
