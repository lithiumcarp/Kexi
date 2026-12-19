import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// One bounded spring for menus and alerts. The underlying page never scales.
class P2PopupMotion extends StatefulWidget {
  const P2PopupMotion({
    super.key,
    required this.animation,
    required this.child,
    this.alignment = Alignment.center,
    this.offset = const Offset(0, 12),
    this.fade = false,
    this.compact = false,
  });
  final Animation<double> animation;
  final Widget child;
  final Alignment alignment;
  final Offset offset;
  final bool fade, compact;
  static const duration = Duration(milliseconds: 380);
  static const reverseDuration = Duration(milliseconds: 220);
  static final Curve arrival = _PopupSpring();
  @override
  State<P2PopupMotion> createState() => _P2PopupMotionState();
}

class _PopupSpring extends Curve {
  final _spring = SpringSimulation(
    const SpringDescription(mass: 1, stiffness: 220, damping: 24),
    0,
    1,
    0,
  );
  @override
  double transformInternal(double t) => _spring.x(t * .6);
}

class _P2PopupMotionState extends State<P2PopupMotion> {
  late CurvedAnimation _progress;
  void _bind() => _progress = CurvedAnimation(
    parent: widget.animation,
    curve: P2PopupMotion.arrival,
    reverseCurve: const Cubic(.25, .46, .45, .94),
  );
  @override
  void initState() {
    super.initState();
    _bind();
  }

  @override
  void didUpdateWidget(P2PopupMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      _progress.dispose();
      _bind();
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _progress,
      child: widget.child,
      builder: (context, child) {
        final p = _progress.value;
        return IgnorePointer(
          ignoring:
              widget.animation.status == AnimationStatus.reverse || p < .55,
          child: Transform.translate(
            offset: widget.offset * (1 - p),
            child: Transform(
              alignment: widget.alignment,
              transform: Matrix4.diagonal3Values(
                (widget.compact ? .94 : .86) + (widget.compact ? .06 : .14) * p,
                (widget.compact ? .92 : .82) + (widget.compact ? .08 : .18) * p,
                1,
              ),
              child: widget.fade
                  ? Opacity(opacity: p.clamp(0.0, 1.0), child: child)
                  : child,
            ),
          ),
        );
      },
    );
  }
}

class P2PopupRoute<T> extends RawDialogRoute<T> {
  P2PopupRoute({
    required super.pageBuilder,
    required bool reducedMotion,
    super.barrierDismissible,
    super.barrierLabel,
    super.barrierColor = Colors.transparent,
    super.transitionBuilder,
  }) : super(
         transitionDuration: reducedMotion
             ? Duration.zero
             : P2PopupMotion.duration,
       );
  @override
  Duration get reverseTransitionDuration => transitionDuration == Duration.zero
      ? Duration.zero
      : P2PopupMotion.reverseDuration;
}
