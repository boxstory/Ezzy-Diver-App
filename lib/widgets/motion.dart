import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// A consistent push transition for the whole app: a short fade combined with a
/// small upward slide. Use in place of [MaterialPageRoute] for navigations.
class EzzyPageRoute<T> extends PageRouteBuilder<T> {
  EzzyPageRoute({required WidgetBuilder builder, super.settings, super.fullscreenDialog})
      : super(
          transitionDuration: const Duration(milliseconds: 280),
          reverseTransitionDuration: const Duration(milliseconds: 200),
          pageBuilder: (context, animation, secondary) => builder(context),
          transitionsBuilder: (context, animation, secondary, child) {
            final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(begin: const Offset(0, 0.035), end: Offset.zero).animate(curved),
                child: child,
              ),
            );
          },
        );
}

/// Fades and lifts its [child] into place once, on first build. Use for list
/// items or a screen body appearing after load. Honors the platform's
/// reduce-motion / disable-animations accessibility setting.
class FadeInUp extends StatefulWidget {
  const FadeInUp({super.key, required this.child, this.delay = Duration.zero, this.duration});
  final Widget child;
  final Duration delay;
  final Duration? duration;

  @override
  State<FadeInUp> createState() => _FadeInUpState();
}

class _FadeInUpState extends State<FadeInUp> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration ?? const Duration(milliseconds: 320),
  );
  late final Animation<double> _fade =
      CurvedAnimation(parent: _c, curve: Curves.easeOut);
  late final Animation<Offset> _slide =
      Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero)
          .animate(CurvedAnimation(parent: _c, curve: Curves.easeOutCubic));

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      Future.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Respect the OS "remove animations" setting — jump straight to shown.
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}

/// Thin wrapper over [HapticFeedback] so taps feel responsive, with a global
/// off-switch (useful for tests and a future user preference). No-op on web.
class Haptics {
  Haptics._();

  static bool enabled = true;

  static void selection() {
    if (enabled) HapticFeedback.selectionClick();
  }

  static void light() {
    if (enabled) HapticFeedback.lightImpact();
  }

  static void success() {
    if (enabled) HapticFeedback.mediumImpact();
  }

  static void error() {
    if (enabled) HapticFeedback.heavyImpact();
  }
}

/// Tweens a number from 0 up to [end] once, on first build, and rebuilds
/// [builder] with the running value — a premium cue for hero figures. Honors
/// the OS reduce-motion setting: when animations are disabled it shows [end]
/// immediately with no tween.
class CountUp extends StatefulWidget {
  const CountUp(
    this.end, {
    super.key,
    required this.builder,
    this.duration = const Duration(milliseconds: 650),
  });

  final double end;
  final Widget Function(BuildContext context, double value) builder;
  final Duration duration;

  @override
  State<CountUp> createState() => _CountUpState();
}

class _CountUpState extends State<CountUp> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration);
  late Animation<double> _a = _tween();
  bool _reduce = false;

  Animation<double> _tween() =>
      Tween<double>(begin: 0, end: widget.end).animate(CurvedAnimation(parent: _c, curve: Curves.easeOutCubic));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_reduce) _c.forward();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
  }

  @override
  void didUpdateWidget(CountUp old) {
    super.didUpdateWidget(old);
    if (old.end != widget.end) {
      _a = _tween();
      if (!_reduce) _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_reduce) return widget.builder(context, widget.end);
    return AnimatedBuilder(
      animation: _a,
      builder: (ctx, _) => widget.builder(ctx, _a.value),
    );
  }
}

/// Wraps a tappable [child] with a brief scale-down on press plus a selection
/// haptic — a cheap, premium press cue. Honors the OS reduce-motion setting:
/// when animations are disabled it is a plain tap with no scaling.
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    required this.onTap,
    this.scale = 0.97,
  });

  final Widget child;
  final VoidCallback onTap;
  final double scale;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 90),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _tap() {
    Haptics.selection();
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce) {
      return GestureDetector(
        key: const ValueKey('pressable-static'),
        behavior: HitTestBehavior.opaque,
        onTap: _tap,
        child: widget.child,
      );
    }
    return GestureDetector(
      key: const ValueKey('pressable-animated'),
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _c.forward(),
      onTapUp: (_) => _c.reverse(),
      onTapCancel: () => _c.reverse(),
      onTap: _tap,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Transform.scale(
          scale: 1 - (1 - widget.scale) * _c.value,
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}
