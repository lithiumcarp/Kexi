import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

const _staggerMs = 35.0;
const _enterDelayMs = 40.0;
const _enterMs = 400.0;
const _exitMs = 280.0;
const _blur = 11.0;
const _curve = Cubic(.16, 1, .3, 1);

/// How far (in row heights) a glyph drifts while rolling in or out. Kept well
/// under one row: opacity and blur carry the exit, not a mask edge.
const aiModeTextTravel = .36;

/// Y is measured in row heights, independent of font size and text scaling.
@immutable
class AiModeTextPose {
  const AiModeTextPose(this.y, this.opacity, this.blur);
  final double y, opacity, blur;
}

/// Shared sampling keeps interruption snapshots and painting on the same clock.
@visibleForTesting
AiModeTextPose sampleAiModeTextRoll({
  required double milliseconds,
  required int index,
  bool entering = true,
  AiModeTextPose? from,
}) {
  final delay = index * _staggerMs + (entering ? _enterDelayMs : 0);
  final progress = ((milliseconds - delay) / (entering ? _enterMs : _exitMs))
      .clamp(0.0, 1.0);
  final eased = _curve.transform(progress);
  final start =
      from ??
      (entering
          ? const AiModeTextPose(1, 0, _blur)
          : const AiModeTextPose(0, 1, 0));
  final end = entering
      ? const AiModeTextPose(0, 1, 0)
      : const AiModeTextPose(-1, 0, _blur);
  return AiModeTextPose(
    start.y + (end.y - start.y) * eased,
    start.opacity + (end.opacity - start.opacity) * eased,
    start.blur + (end.blur - start.blur) * eased,
  );
}

/// An unclipped blur roll, with one controller and at most two cached text runs.
/// Text is laid out only on content/style/geometry changes, never per frame.
/// At rest this returns ordinary sharp Text with no painter/filter/ticker work.
class AiModeText extends StatefulWidget {
  const AiModeText(
    this.text, {
    super.key,
    this.style,
    this.perCharacter = false,
  });
  final String text;
  final TextStyle? style;
  final bool perCharacter;

  @override
  State<AiModeText> createState() => _AiModeTextState();
}

class _AiModeTextState extends State<AiModeText>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(vsync: this, value: 1)
    ..addStatusListener(_status);
  _FrozenText? _outgoing;
  Object? _layoutKey;
  _TextRun? _currentRun, _previousRun;
  bool get _reduced => MediaQuery.disableAnimationsOf(context);
  int _count(String text) => widget.perCharacter ? text.characters.length : 1;
  double get _milliseconds =>
      _motion.value * (_motion.duration?.inMicroseconds ?? 0) / 1000;

  void _clearLayout() {
    _currentRun?.dispose();
    _previousRun?.dispose();
    _currentRun = _previousRun = null;
    _layoutKey = null;
  }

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

  _FrozenText _incomingSnapshot(String text) => _FrozenText(
    text,
    List.generate(
      _count(text),
      (i) => _motion.isCompleted
          ? const AiModeTextPose(0, 1, 0)
          : sampleAiModeTextRoll(milliseconds: _milliseconds, index: i),
    ),
  );

  @override
  void didUpdateWidget(AiModeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text == widget.text) return;
    if (_reduced) {
      _outgoing = null;
      _motion.value = 1;
      return;
    }
    var source = _incomingSnapshot(oldWidget.text);
    final previous = _outgoing;
    if (_motion.isAnimating && previous != null) {
      final oldSource = _FrozenText(
        previous.text,
        List.generate(
          previous.poses.length,
          (i) => sampleAiModeTextRoll(
            milliseconds: _milliseconds,
            index: i,
            entering: false,
            from: previous.poses[i],
          ),
        ),
      );
      // Retain the dominant visible run at its current pose, not a full-opacity
      // stale label. Rapid scrubbing cannot accumulate historical text layers.
      if (oldSource.visibility > source.visibility) source = oldSource;
    }
    _outgoing = source;
    final count = math.max(_count(widget.text), source.poses.length);
    _motion.duration = Duration(
      milliseconds:
          (_enterDelayMs + _enterMs + math.max(0, count - 1) * _staggerMs)
              .round(),
    );
    _motion.forward(from: 0);
  }

  @override
  void dispose() {
    _motion.dispose();
    _clearLayout();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    // A stable line box for both runs. Generous: CJK glyphs, accents and
    // descenders must sit fully inside it at rest. The roll itself is NOT
    // confined to this box (no ClipRect): glyphs travel a fraction of a row
    // and dissolve through opacity + Gaussian blur, so nothing is sliced.
    final lineHeight = math.max(style.height ?? 1.4, 1.4);
    final height = scaler.scale(style.fontSize ?? 14) * lineHeight + 8;
    return Semantics(
      label: widget.text,
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: SizedBox(
            height: height,
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (_outgoing == null || _reduced) {
                  _clearLayout();
                  return Center(
                    heightFactor: 1,
                    child: Text(
                      widget.text,
                      style: style,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }
                final width = constraints.maxWidth.isFinite
                    ? constraints.maxWidth
                    : 600.0;
                final key = (
                  widget.text,
                  _outgoing!.text,
                  style,
                  scaler,
                  direction,
                  locale,
                  width,
                  widget.perCharacter,
                );
                if (_layoutKey != key) {
                  _clearLayout();
                  _currentRun = _TextRun.layout(
                    widget.text,
                    style,
                    scaler,
                    direction,
                    locale,
                    width,
                    widget.perCharacter,
                  );
                  _previousRun = _TextRun.layout(
                    _outgoing!.text,
                    style,
                    scaler,
                    direction,
                    locale,
                    width,
                    widget.perCharacter,
                  );
                  _layoutKey = key;
                }
                return CustomPaint(
                  key: const Key('ai-mode-rolling-paint'),
                  size: Size(width, height),
                  painter: _RollPainter(
                    _motion,
                    _currentRun!,
                    _previousRun!,
                    _outgoing!,
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _FrozenText {
  const _FrozenText(this.text, this.poses);
  final String text;
  final List<AiModeTextPose> poses;
  double get visibility => poses.isEmpty
      ? 0
      : poses.fold(0.0, (sum, p) => sum + p.opacity) / poses.length;
}

class _Glyph {
  const _Glyph(this.painter, this.index);
  final TextPainter painter;
  final int index;
}

class _TextRun {
  const _TextRun(this.glyphs, this.width);
  final List<_Glyph> glyphs;
  final double width;

  static _TextRun layout(
    String text,
    TextStyle style,
    TextScaler scaler,
    TextDirection direction,
    Locale? locale,
    double maxWidth,
    bool split,
  ) {
    TextPainter measure(String value) => TextPainter(
      text: TextSpan(text: value, style: style),
      textDirection: direction,
      textScaler: scaler,
      locale: locale,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    if (!split) {
      final painter = measure(text);
      return _TextRun([_Glyph(painter, 0)], painter.width);
    }
    final glyphs = <_Glyph>[];
    var width = 0.0;
    final ellipsis = measure('…');
    final chars = text.characters.toList();
    for (var i = 0; i < chars.length; i++) {
      final painter = measure(chars[i]);
      final reserve = i < chars.length - 1 ? ellipsis.width : 0;
      if (width + painter.width + reserve > maxWidth) {
        painter.dispose();
        // Match the rest-state one-line overflow without shrinking system text.
        glyphs.add(_Glyph(ellipsis, i));
        return _TextRun(glyphs, width + ellipsis.width);
      }
      glyphs.add(_Glyph(painter, i));
      width += painter.width;
    }
    ellipsis.dispose();
    return _TextRun(glyphs, width);
  }

  void dispose() {
    for (final glyph in glyphs) {
      glyph.painter.dispose();
    }
  }
}

class _RollPainter extends CustomPainter {
  _RollPainter(this.motion, this.current, this.previous, this.frozen)
    : super(repaint: motion);
  final AnimationController motion;
  final _TextRun current, previous;
  final _FrozenText frozen;
  Size? _maskSize;
  ui.Shader? _mask;

  @override
  void paint(Canvas canvas, Size size) {
    final milliseconds = motion.value * motion.duration!.inMicroseconds / 1000;
    // Glyphs travel only part of a row, so the outgoing word visibly drifts
    // and dissolves instead of being pushed through a hard row boundary.
    final travel = size.height * aiModeTextTravel;
    // Paint region overflows the row; nothing here clips to the line box.
    final spill = travel + _blur * 3 + 2;
    final region = Rect.fromLTRB(
      -spill,
      -spill,
      size.width + spill,
      size.height + spill,
    );
    if (_maskSize != size) {
      _maskSize = size;
      // Soft safety fade far outside the row: opaque across the line box,
      // reaching zero only at the spill edge, so blur tails never end in a
      // straight horizontal cut.
      final top = spill / region.height;
      final bottom = 1 - top;
      _mask = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [
          Color(0x00FFFFFF),
          Color(0xFFFFFFFF),
          Color(0xFFFFFFFF),
          Color(0x00FFFFFF),
        ],
        stops: [0, top, bottom, 1],
      ).createShader(region);
    }
    canvas.saveLayer(region, Paint());
    void draw(_TextRun run, bool entering) {
      var x = (size.width - run.width) / 2;
      for (final glyph in run.glyphs) {
        final pose = sampleAiModeTextRoll(
          milliseconds: milliseconds,
          index: glyph.index,
          entering: entering,
          from: entering ? null : frozen.poses[glyph.index],
        );
        final painter = glyph.painter;
        if (pose.opacity > .001) {
          final offset = Offset(
            x,
            (size.height - painter.height) / 2 + pose.y * travel,
          );
          final needsLayer = pose.blur > .01 || pose.opacity < .999;
          if (needsLayer) {
            final bounds = (offset & painter.size).inflate(pose.blur * 3 + 1);
            canvas.saveLayer(
              bounds,
              Paint()
                ..color = Color.fromRGBO(
                  255,
                  255,
                  255,
                  pose.opacity.clamp(0, 1),
                )
                ..imageFilter = pose.blur > .01
                    ? ui.ImageFilter.blur(
                        sigmaX: pose.blur,
                        sigmaY: pose.blur,
                        tileMode: TileMode.decal,
                      )
                    : null,
            );
          }
          painter.paint(canvas, offset);
          if (needsLayer) canvas.restore();
        }
        x += painter.width;
      }
    }

    draw(previous, false);
    draw(current, true);
    canvas.drawRect(
      region,
      Paint()
        ..shader = _mask
        ..blendMode = BlendMode.dstIn,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RollPainter oldDelegate) =>
      current != oldDelegate.current ||
      previous != oldDelegate.previous ||
      frozen != oldDelegate.frozen ||
      motion != oldDelegate.motion;
}
