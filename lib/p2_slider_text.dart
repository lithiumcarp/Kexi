import 'dart:ui' show FontFeature, ImageFilter;

import 'package:flutter/material.dart';

/// At most two tiny text layers; filters and ticker are absent when settled.
class P2SliderText extends StatefulWidget {
  const P2SliderText(
    this.text, {
    super.key,
    this.style,
    this.align = TextAlign.center,
    this.animateChanges = true,
    this.settle = 0,
    this.direction = 1,
  });
  final String text;
  final TextStyle? style;
  final TextAlign align;
  final bool animateChanges;
  final int settle, direction;
  @override
  State<P2SliderText> createState() => _P2SliderTextState();
}

class _P2SliderTextState extends State<P2SliderText>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 380),
  )..addStatusListener(_status);
  String? _outgoing;
  bool _interrupted = false, _settling = false;
  bool get _reduced => MediaQuery.disableAnimationsOf(context);
  void _status(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted && _outgoing != null) {
      setState(() => _outgoing = null);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduced) {
      _outgoing = null;
      _motion.value = 1;
    }
  }

  @override
  void didUpdateWidget(P2SliderText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) {
      _settling = false;
      if (_reduced || !widget.animateChanges) {
        _outgoing = null;
        _motion.value = 1;
        return;
      }
      _interrupted = _motion.isAnimating;
      _outgoing = _interrupted ? null : old.text;
      _motion.duration = const Duration(milliseconds: 380);
      _motion.forward(from: 0);
    } else if (old.settle != widget.settle && !_reduced) {
      _outgoing = null;
      _settling = true;
      _motion.duration = const Duration(milliseconds: 200);
      _motion.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  double _segment(double t, double start, double end, Curve curve) =>
      curve.transform(((t - start) / (end - start)).clamp(0.0, 1.0));
  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style
        .merge(widget.style)
        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final current = RepaintBoundary(
      child: Text(
        widget.text,
        style: style,
        textAlign: widget.align,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    final alignment = switch (widget.align) {
      TextAlign.left || TextAlign.start => Alignment.centerLeft,
      TextAlign.right || TextAlign.end => Alignment.centerRight,
      _ => Alignment.center,
    };
    Widget effect(Widget child, {required bool outgoing}) => AnimatedBuilder(
      animation: _motion,
      child: child,
      builder: (context, text) {
        if (_motion.isCompleted || _reduced) return text!;
        final t = _motion.value;
        double blur, scale, opacity, y;
        final em = style.fontSize ?? 14;
        if (_settling) {
          final v = const Cubic(.16, 1, .3, 1).transform(t);
          blur = 1.2 * (1 - v);
          scale = 1 + .025 * (1 - v);
          opacity = 1;
          y = 0;
        } else if (outgoing) {
          final v = t * 380 / 240;
          if (v >= 1) return const SizedBox.shrink();
          final a = _segment(v, 0, .5, const Cubic(.32, 0, .67, .5));
          final b = _segment(v, .5, 1, const Cubic(.25, .46, .45, .94));
          opacity = v < .5 ? 1 - .35 * a : .65 * (1 - b);
          scale = v < .5 ? 1 - .05 * a : .95 - .09 * b;
          blur = v < .5 ? 3.5 * a : 3.5 + 4.5 * b;
          y = -widget.direction * .14 * em * v;
        } else {
          final a = _segment(t, 0, .4, const Cubic(.22, .61, .36, 1));
          final b = _segment(t, .4, .78, const Cubic(.22, .61, .36, 1));
          final c = _segment(t, .78, 1, const Cubic(.16, 1, .3, 1));
          if (t < .4) {
            opacity =
                (_interrupted ? .5 : .28) +
                (.82 - (_interrupted ? .5 : .28)) * a;
            scale = 1.12 - .075 * a;
            blur = (_interrupted ? 5 : 9) + (4.2 - (_interrupted ? 5 : 9)) * a;
            y = .2 - .125 * a;
          } else if (t < .78) {
            opacity = .82 + .18 * b;
            scale = 1.045 - .037 * b;
            blur = 4.2 - 3.4 * b;
            y = .075 - .063 * b;
          } else {
            opacity = 1;
            scale = 1.008 - .008 * c;
            blur = .8 * (1 - c);
            y = .012 * (1 - c);
          }
          y *= widget.direction * em;
        }
        return Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, y),
            child: Transform.scale(
              scale: scale,
              child: ImageFiltered(
                enabled: blur > .01,
                imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: text,
              ),
            ),
          ),
        );
      },
    );
    return Semantics(
      label: widget.text,
      child: ExcludeSemantics(
        child: Stack(
          clipBehavior: Clip.none,
          alignment: alignment,
          children: [
            if (_outgoing != null)
              Positioned.fill(
                child: Align(
                  alignment: alignment,
                  child: effect(
                    RepaintBoundary(
                      child: Text(
                        _outgoing!,
                        style: style,
                        textAlign: widget.align,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    outgoing: true,
                  ),
                ),
              ),
            Align(
              alignment: alignment,
              heightFactor: 1,
              child: effect(current, outgoing: false),
            ),
          ],
        ),
      ),
    );
  }
}
