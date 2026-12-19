import 'package:flutter/material.dart';

/// R12d: swipe left/right on the single-day timeline to browse days. The
/// content follows the finger with resistance and fades a little; past a
/// distance or fling threshold it commits [onStep] (+1 next day, -1 previous).
/// Owning the horizontal drag here keeps the tab pager from switching tabs
/// when the gesture starts on the timeline (tabs still switch from the dock).
class R12DaySwipe extends StatefulWidget {
  const R12DaySwipe({
    super.key,
    required this.onStep,
    required this.child,
    this.canStep,
  });
  final ValueChanged<int> onStep;
  final bool Function(int delta)? canStep;
  final Widget child;
  @override
  State<R12DaySwipe> createState() => _R12DaySwipeState();
}

class _R12DaySwipeState extends State<R12DaySwipe>
    with SingleTickerProviderStateMixin {
  double _dx = 0;
  late final AnimationController _back = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  )..addListener(() => setState(() => _dx = _from * (1 - _back.value)));
  double _from = 0;

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  void _settle() {
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _dx = 0);
      return;
    }
    _from = _dx;
    _back.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final t = (_dx.abs() / width).clamp(0.0, 1.0);
    return GestureDetector(
      key: const Key('r12-day-swipe'),
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _back.stop(),
      onHorizontalDragUpdate: (d) {
        final delta = d.primaryDelta ?? 0;
        // Rubber band: half speed, and quarter speed toward a blocked side.
        final dir = (_dx + delta) < 0 ? 1 : -1;
        final blocked = !(widget.canStep?.call(dir) ?? true);
        setState(() => _dx += delta * (blocked ? .18 : .5));
      },
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        final dir = (_dx < 0 || v < -500) ? 1 : -1;
        final go =
            (_dx.abs() > 56 || v.abs() > 500) &&
            (widget.canStep?.call(dir) ?? true);
        if (go) widget.onStep(dir);
        _settle();
      },
      onHorizontalDragCancel: _settle,
      child: Transform.translate(
        offset: Offset(_dx, 0),
        child: Opacity(opacity: 1 - t * .5, child: widget.child),
      ),
    );
  }
}
