import 'package:material_ui/material_ui.dart';
import '../theme.dart';

/// A single shimmering placeholder block. Compose several to sketch the shape
/// of content that is still loading. Brightness-aware via [EzzyTokens].
class EzzySkeleton extends StatefulWidget {
  const EzzySkeleton({super.key, this.width, this.height = 14, this.radius = 8});

  /// Null width = fill available horizontal space.
  final double? width;
  final double height;
  final double radius;

  @override
  State<EzzySkeleton> createState() => _EzzySkeletonState();
}

class _EzzySkeletonState extends State<EzzySkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1250))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.ez.isDark;
    final base = dark ? Colors.white.withValues(alpha: 0.06) : EzzyColors.grey100;
    final highlight = dark ? Colors.white.withValues(alpha: 0.16) : const Color(0xFFE9EDF3);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              colors: [base, highlight, base],
              stops: const [0.25, 0.5, 0.75],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              transform: _SlideGradient(_c.value),
            ),
          ),
        );
      },
    );
  }
}

/// Slides the gradient horizontally from off-left to off-right as [t] goes 0→1,
/// producing the travelling shimmer highlight.
class _SlideGradient extends GradientTransform {
  const _SlideGradient(this.t);
  final double t;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * (t * 2 - 1), 0, 0);
}

/// A card-shaped skeleton: a title line and a few body lines inside a surface.
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key, this.lines = 3});
  final int lines;

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ez.surface,
        borderRadius: BorderRadius.circular(EzzyColors.radiusMd),
        border: Border.all(color: ez.surfaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const EzzySkeleton(width: 140, height: 16),
          const SizedBox(height: 16),
          for (var i = 0; i < lines; i++) ...[
            EzzySkeleton(width: i.isEven ? double.infinity : 220),
            if (i != lines - 1) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

/// A full-page stack of skeleton cards for an initial screen load.
class SkeletonPage extends StatelessWidget {
  const SkeletonPage({super.key, this.cards = 3});
  final int cards;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      physics: const NeverScrollableScrollPhysics(),
      itemCount: cards,
      separatorBuilder: (_, __) => const SizedBox(height: 16),
      itemBuilder: (_, i) => SkeletonCard(lines: i == 0 ? 2 : 3),
    );
  }
}
