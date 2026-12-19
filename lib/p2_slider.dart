import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'p2_effects.dart';
import 'p2_haptics.dart';
import 'p2_palette.dart';

/// Native gestures and accessibility; vector material, no backdrop filtering.
class P2Slider extends StatefulWidget {
  const P2Slider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.onChangeEnd,
    this.label,
    this.semanticLabel,
    this.semanticFormatterCallback,
    this.spectrum,
    this.sliderKey,
    this.stopLabels,
    this.large = false,
  });
  final double value, min, max;
  final int? divisions;
  final ValueChanged<double>? onChanged, onChangeEnd;
  final String? label, semanticLabel;
  final SemanticFormatterCallback? semanticFormatterCallback;
  final List<Color>? spectrum;
  final Key? sliderKey;
  final List<String>? stopLabels;
  final bool large;
  @override
  State<P2Slider> createState() => _P2SliderState();
}

class _P2SliderState extends State<P2Slider> with TickerProviderStateMixin {
  late final _press = AnimationController(vsync: this);
  late final _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
    value: 1,
  );
  double? _finger, _released;
  double _grabOffset = 0;
  double? _startValue, _lastEmitted;
  bool _accepted = false, _cancelled = false;
  int? _pointer, _step;
  double get _height => widget.large ? 64 : 52;
  double get _inset => _height / 2;
  bool get _enabled => widget.onChanged != null && widget.max > widget.min;
  bool get _reduced => MediaQuery.disableAnimationsOf(context);
  double get _fraction => widget.max == widget.min
      ? 0
      : ((widget.value - widget.min) / (widget.max - widget.min)).clamp(0, 1);
  double get _visual {
    if (_finger != null) return _finger!;
    if (_released == null || _settle.isCompleted) return _fraction;
    const omega = 30.0, zeta = .86;
    final t = _settle.value * .45,
        decay = zeta * omega,
        frequency = omega * math.sqrt(1 - zeta * zeta);
    final response =
        math.exp(-decay * t) *
        (math.cos(frequency * t) + decay / frequency * math.sin(frequency * t));
    return (_fraction + (_released! - _fraction) * response).clamp(0, 1);
  }

  double _valueAt(double fraction) {
    final d = widget.divisions;
    return widget.min +
        (widget.max - widget.min) *
            (d == null ? fraction : (fraction * d).round() / d);
  }

  void _pressTo(double target) {
    if (_reduced) {
      _press.value = 0;
      return;
    }
    _press.animateTo(
      target,
      duration: Duration(milliseconds: target == 1 ? 135 : 290),
      curve: target == 1
          ? const Cubic(.2, .8, .25, 1)
          : const Cubic(.18, .9, .22, 1),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduced) {
      _press.value = 0;
      _settle.value = 1;
    }
  }

  @override
  void didUpdateWidget(P2Slider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_enabled && _pointer != null) {
      _finger = null;
      _released = null;
      _pointer = null;
      _press.value = 0;
      _settle.value = 1;
    }
  }

  void _point(PointerEvent event, double width) {
    if (!_enabled || (_pointer != null && _pointer != event.pointer)) return;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final span = math.max(1, width - 2 * _inset);
    if (event is PointerDownEvent) {
      _accepted = false;
      _cancelled = false;
      _startValue = widget.value;
      _lastEmitted = widget.value;
      final current = _visual,
          center = _inset + span * (rtl ? 1 - current : current);
      _grabOffset =
          (event.localPosition.dx - center).abs() <= _height * 129 / 468
          ? event.localPosition.dx - center
          : 0;
      _settle.stop();
      _pressTo(1);
    }
    _pointer = event.pointer;
    final physical = ((event.localPosition.dx - _grabOffset - _inset) / span)
        .clamp(0.0, 1.0);
    setState(() => _finger = rtl ? 1 - physical : physical);
    // Native recognizers still arbitrate with vertical scrolling. Once they
    // accept, use the same offset-aware value for both preview and commit.
    if (_accepted) _change(_valueAt(_finger!));
  }

  void _start(double value) {
    _cancelled = false;
    _accepted = true;
    _step = widget.divisions == null
        ? null
        : (_fraction * widget.divisions!).round();
    _settle.stop();
    _pressTo(1);
  }

  void _change(double value) {
    if (_cancelled) return;
    final next = _finger == null ? value : _valueAt(_finger!);
    if (_pointer != null && next == _lastEmitted) return;
    _lastEmitted = next;
    final step = widget.divisions == null
        ? null
        : ((next - widget.min) / (widget.max - widget.min) * widget.divisions!)
              .round();
    if (step != null && step != _step) P2HapticScope.selection(context);
    _step = step;
    widget.onChanged?.call(next);
  }

  void _release() {
    setState(() {
      _released = _finger;
      _finger = null;
      _pointer = null;
      _accepted = false;
    });
    _pressTo(0);
    if (_reduced) {
      _settle.value = 1;
    } else {
      _settle.forward(from: 0);
    }
  }

  void _end(double value) {
    if (_cancelled) return;
    final next = _finger == null ? value : _valueAt(_finger!);
    _release();
    widget.onChangeEnd?.call(next);
  }

  void _cancelPointer() {
    _cancelled = true;
    if (_accepted && _startValue != null && _lastEmitted != _startValue) {
      widget.onChanged?.call(_startValue!);
    }
    _release();
  }

  void _choose(int index) {
    if (!_enabled) return;
    final next =
        widget.min + (widget.max - widget.min) * index / widget.divisions!;
    _settle.stop();
    _released = null;
    if (next != widget.value) P2HapticScope.selection(context);
    widget.onChanged?.call(next);
    widget.onChangeEnd?.call(next);
  }

  @override
  void dispose() {
    _press.dispose();
    _settle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    assert(widget.divisions == null || widget.divisions! > 0);
    assert(
      widget.stopLabels == null ||
          (widget.divisions != null &&
              widget.stopLabels!.length == widget.divisions! + 1),
    );
    final p = P2Palette.of(context);
    final labels = widget.stopLabels;
    final glass = P2EffectsScope.enabledOf(context),
        liquid = P2EffectsScope.liquidEnabledOf(context);
    return RepaintBoundary(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: Listenable.merge([_press, _settle]),
            builder: (context, _) {
              final fraction = _visual;
              final track = _CapsuleTrack(
                fraction: fraction,
                height: _height,
                press: _press.value,
                divisions: widget.divisions,
                colors: widget.spectrum,
              );
              return LayoutBuilder(
                builder: (context, constraints) => Listener(
                  onPointerDown: (e) => _point(e, constraints.maxWidth),
                  onPointerMove: (e) {
                    if (_pointer == e.pointer) _point(e, constraints.maxWidth);
                  },
                  onPointerUp: (e) => Future.microtask(() {
                    if (mounted && _pointer == e.pointer) _release();
                  }),
                  onPointerCancel: (e) {
                    if (_pointer == e.pointer) _cancelPointer();
                  },
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: _height,
                      activeTrackColor: p.primary,
                      inactiveTrackColor: p.line.withValues(alpha: .55),
                      disabledActiveTrackColor: p.muted.withValues(alpha: .25),
                      disabledInactiveTrackColor: p.line.withValues(alpha: .3),
                      thumbColor: p.dark ? p.ink : const Color(0xFFFFFEFB),
                      disabledThumbColor: p.inset,
                      overlayShape: SliderComponentShape.noOverlay,
                      trackShape: track,
                      thumbShape: _RoundThumb(
                        track: track,
                        fraction: fraction,
                        press: _reduced ? 0 : _press.value,
                        glass: glass,
                        liquid: liquid,
                        ink: p.primary,
                      ),
                      tickMarkShape: SliderTickMarkShape.noTickMark,
                      showValueIndicator: ShowValueIndicator.never,
                    ),
                    child: SizedBox(
                      height: _height,
                      child: Semantics(
                        enabled: _enabled,
                        label: widget.semanticLabel,
                        child: Slider(
                          key: widget.sliderKey,
                          value: widget.value,
                          min: widget.min,
                          max: widget.max,
                          divisions: widget.divisions,
                          padding: EdgeInsets.zero,
                          label: widget.label,
                          semanticFormatterCallback:
                              widget.semanticFormatterCallback,
                          onChangeStart: _enabled ? _start : null,
                          onChanged: _enabled ? _change : null,
                          onChangeEnd: _enabled ? _end : null,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (labels != null)
            LayoutBuilder(
              builder: (context, constraints) {
                final span = math.max(1.0, constraints.maxWidth - _height);
                final buttonWidth = math.max(
                  44.0,
                  math.min(_height, span / widget.divisions!),
                );
                final scale = MediaQuery.textScalerOf(context).scale(12);
                final lines = labels
                    .map((s) => (s.length * scale / buttonWidth).ceil())
                    .reduce(math.max);
                final labelHeight = math.max(48.0, lines * scale * 1.5 + 16);
                return SizedBox(
                  height: labelHeight,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (var i = 0; i < labels.length; i++)
                        Positioned(
                          left:
                              _inset +
                              span *
                                  (Directionality.of(context) ==
                                          TextDirection.rtl
                                      ? 1 - i / widget.divisions!
                                      : i / widget.divisions!) -
                              buttonWidth / 2,
                          top: 0,
                          width: buttonWidth,
                          height: labelHeight,
                          child: Semantics(
                            selected:
                                (_fraction * widget.divisions!).round() == i,
                            child: TextButton(
                              onPressed: _enabled ? () => _choose(i) : null,
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                minimumSize: const Size(44, 48),
                                tapTargetSize: MaterialTapTargetSize.padded,
                                foregroundColor:
                                    (_fraction * widget.divisions!).round() == i
                                    ? p.primary
                                    : p.muted,
                                textStyle: TextStyle(
                                  fontSize: 12,
                                  height: 1.5,
                                  fontWeight:
                                      (_fraction * widget.divisions!).round() ==
                                          i
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                              ),
                              child: Text(
                                labels[i],
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _RoundThumb extends SliderComponentShape {
  const _RoundThumb({
    required this.track,
    required this.fraction,
    required this.press,
    required this.glass,
    required this.liquid,
    required this.ink,
  });
  final _CapsuleTrack track;
  final double fraction, press;
  double get stretch => 0;
  final bool glass, liquid;
  final Color ink;
  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      Size.square(track.height * 129 / 234);
  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final rect =
        track.paintedRect ??
        track.getPreferredRect(parentBox: parentBox, sliderTheme: sliderTheme);
    final physical = textDirection == TextDirection.ltr
        ? fraction
        : 1 - fraction;
    final actual = Offset(rect.left + rect.width * physical, center.dy);
    final radius = track.height * 129 / 468 * (1 + .055 * press);
    final color = Color.lerp(
      sliderTheme.disabledThumbColor,
      sliderTheme.thumbColor,
      enableAnimation.value,
    )!;
    final canvas = context.canvas;
    // Always lift the thumb: on a filled track a flat white dot vanished
    // (R11 device report: "白点不够明显").
    if (enableAnimation.value > 0) {
      canvas.drawShadow(
        Path()..addOval(Rect.fromCircle(center: actual, radius: radius)),
        Colors.black.withValues(alpha: .30),
        3,
        true,
      );
    }
    final paint = Paint()..color = color;
    if (glass && enableAnimation.value > 0) {
      paint.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(color, Colors.white, .25)!,
          color,
          Color.lerp(color, ink, liquid ? .07 : .035)!,
        ],
      ).createShader(Rect.fromCircle(center: actual, radius: radius));
    }
    canvas.drawCircle(actual, radius, paint);
    canvas.drawCircle(
      actual,
      radius - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = ink.withValues(alpha: .85 * enableAnimation.value + .15),
    );
    // Centre pip in the accent colour marks the exact value.
    canvas.drawCircle(
      actual,
      math.max(2.5, radius * .22),
      Paint()..color = ink.withValues(alpha: .9 * enableAnimation.value),
    );
  }
}

class _CapsuleTrack extends SliderTrackShape {
  _CapsuleTrack({
    required this.fraction,
    required this.height,
    required this.press,
    this.divisions,
    this.colors,
  });
  final double fraction, height, press;
  Rect? paintedRect;
  final int? divisions;
  final List<Color>? colors;
  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) => Rect.fromLTWH(
    offset.dx + height / 2,
    offset.dy + (parentBox.size.height - height) / 2,
    math.max(1, parentBox.size.width - height),
    height,
  );
  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
    );
    paintedRect = rect;
    final canvas = context.canvas;
    final outer = Rect.fromLTWH(
      rect.left - height / 2,
      rect.top,
      parentBox.size.width,
      height,
    ).deflate(.7);
    final active = Color.lerp(
      sliderTheme.disabledActiveTrackColor,
      sliderTheme.activeTrackColor,
      enableAnimation.value,
    )!;
    final inactive = Color.lerp(
      sliderTheme.disabledInactiveTrackColor,
      sliderTheme.inactiveTrackColor,
      enableAnimation.value,
    )!;
    final spectrum = colors;
    Shader? shader;
    if (spectrum != null && spectrum.length >= 2) {
      shader = LinearGradient(
        colors: textDirection == TextDirection.ltr
            ? spectrum
            : spectrum.reversed.toList(),
      ).createShader(outer);
    }
    final radius = Radius.circular(height / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(outer, radius),
      Paint()..color = inactive,
    );
    if (shader != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(outer, radius),
        Paint()
          ..shader = shader
          ..color = Colors.white.withValues(alpha: enableAnimation.value * .38),
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(outer, radius),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = inactive.withValues(alpha: .7),
    );
    final physical = textDirection == TextDirection.ltr
        ? fraction
        : 1 - fraction;
    final center = rect.left + rect.width * physical,
        fillHeight = height * 2 / 3 * (1 + .045 * press),
        fillRadius = height / 3;
    final filled = Rect.fromLTRB(
      textDirection == TextDirection.ltr
          ? rect.left - height / 3
          : center - fillRadius,
      rect.center.dy - fillHeight / 2,
      textDirection == TextDirection.ltr
          ? center + fillRadius
          : rect.right + height / 3,
      rect.center.dy + fillHeight / 2,
    );
    final paint = Paint()..color = active;
    if (shader != null) paint.shader = shader;
    canvas.drawRRect(
      RRect.fromRectAndRadius(filled, Radius.circular(fillHeight / 2)),
      paint,
    );
    final count = divisions;
    if (count != null && count <= 12) {
      for (var i = 0; i <= count; i++) {
        final logical = i / count,
            physical = textDirection == TextDirection.ltr
                ? i / count
                : 1 - i / count;
        canvas.drawCircle(
          Offset(rect.left + rect.width * physical, rect.center.dy),
          height / 12,
          Paint()
            ..color = logical <= fraction
                ? Color.lerp(active, Colors.white, .42)!
                : Color.lerp(inactive, active, .32)!,
        );
      }
    }
  }
}
