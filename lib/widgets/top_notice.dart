import 'package:material_ui/material_ui.dart';
import '../theme.dart';

OverlayEntry? _showing;

/// A message above everything, open sheets included: a snackbar would sit behind
/// the order sheet, where the driver cannot see that a change was refused.
void showTopNotice(BuildContext context, String text,
    {String? action,
    VoidCallback? onAction,
    Duration? duration,
    bool bottom = false,
    bool highlight = false,
    IconData? icon}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  if (_showing?.mounted ?? false) _showing!.remove();
  late final OverlayEntry entry;
  void close() {
    if (entry.mounted) entry.remove();
  }

  entry = OverlayEntry(
    builder: (_) => _TopNotice(
      text,
      action: action,
      duration: duration,
      bottom: bottom,
      highlight: highlight,
      icon: icon,
      onAction: () {
        close();
        onAction?.call();
      },
      onDone: close,
    ),
  );
  _showing = entry;
  overlay.insert(entry);
}

class _TopNotice extends StatefulWidget {
  const _TopNotice(this.text,
      {this.action,
      this.duration,
      this.bottom = false,
      this.highlight = false,
      this.icon,
      required this.onAction,
      required this.onDone});
  final String text;
  final String? action;
  final Duration? duration;
  final bool bottom;
  // A highlighted notice reads as a light tinted callout (visible dark text and
  // a coloured icon) rather than the default navy strip — used for prompts the
  // driver must act on, such as going on duty.
  final bool highlight;
  final IconData? icon;
  final VoidCallback onAction;
  final VoidCallback onDone;
  @override
  State<_TopNotice> createState() => _TopNoticeState();
}

class _TopNoticeState extends State<_TopNotice> with SingleTickerProviderStateMixin {
  late final AnimationController _life;

  @override
  void initState() {
    super.initState();
    _life = AnimationController(
        vsync: this, duration: widget.duration ?? Duration(seconds: widget.action == null ? 6 : 9))
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) widget.onDone();
      })
      ..forward();
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hi = widget.highlight;
    // Highlighted: light red-tinted callout with strong navy text and a red
    // icon/action so it stands out and stays readable. Default: navy strip.
    final bg = hi ? EzzyColors.dangerLight : EzzyColors.navy;
    final fg = hi ? EzzyColors.navy : Colors.white;
    final accent = hi ? EzzyColors.danger : EzzyColors.gold;
    return Positioned(
      left: 12,
      right: 12,
      top: widget.bottom ? null : MediaQuery.paddingOf(context).top + 8,
      bottom: widget.bottom ? MediaQuery.paddingOf(context).bottom + 12 : null,
      child: Semantics(
        liveRegion: true,
        child: Material(
          color: bg,
          elevation: 6,
          borderRadius: BorderRadius.circular(EzzyColors.radiusSm),
          child: InkWell(
            onTap: widget.onDone,
            borderRadius: BorderRadius.circular(EzzyColors.radiusSm),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              child: Row(children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, color: hi ? EzzyColors.danger : fg, size: 20),
                  const SizedBox(width: 10),
                ],
                Expanded(
                    child: Text(widget.text,
                        style: TextStyle(
                            color: fg, fontSize: 14, fontWeight: hi ? FontWeight.w600 : FontWeight.w400))),
                if (widget.action != null)
                  TextButton(
                    onPressed: widget.onAction,
                    child: Text(widget.action!,
                        style: TextStyle(color: accent, fontWeight: FontWeight.w700)),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(Icons.close, color: hi ? EzzyColors.grey500 : Colors.white70, size: 18),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
