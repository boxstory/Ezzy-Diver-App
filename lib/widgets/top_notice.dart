import 'package:flutter/material.dart';
import '../theme.dart';

OverlayEntry? _showing;

/// A message above everything, open sheets included: a snackbar would sit behind
/// the order sheet, where the driver cannot see that a change was refused.
void showTopNotice(BuildContext context, String text,
    {String? action, VoidCallback? onAction, Duration? duration, bool bottom = false}) {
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
      {this.action, this.duration, this.bottom = false, required this.onAction, required this.onDone});
  final String text;
  final String? action;
  final Duration? duration;
  final bool bottom;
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
  Widget build(BuildContext context) => Positioned(
        left: 12,
        right: 12,
        top: widget.bottom ? null : MediaQuery.paddingOf(context).top + 8,
        bottom: widget.bottom ? MediaQuery.paddingOf(context).bottom + 12 : null,
        child: Semantics(
          liveRegion: true,
          child: Material(
            color: EzzyColors.navy,
            elevation: 6,
            borderRadius: BorderRadius.circular(EzzyColors.radiusSm),
            child: InkWell(
              onTap: widget.onDone,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                child: Row(children: [
                  Expanded(child: Text(widget.text, style: const TextStyle(color: Colors.white, fontSize: 14))),
                  if (widget.action != null)
                    TextButton(
                      onPressed: widget.onAction,
                      child: Text(widget.action!,
                          style: const TextStyle(color: EzzyColors.gold, fontWeight: FontWeight.w700)),
                    )
                  else
                    const Padding(
                      padding: EdgeInsets.all(6),
                      child: Icon(Icons.close, color: Colors.white70, size: 18),
                    ),
                ]),
              ),
            ),
          ),
        ),
      );
}
