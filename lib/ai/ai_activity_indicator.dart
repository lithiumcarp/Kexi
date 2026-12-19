import 'package:flutter/material.dart';

import '../p2_palette.dart';
import 'ai_soft_switcher.dart';

/// ChatGPT-style in-flight line (R12): a shimmering "Thinking" label with a
/// live second counter. Once the reply starts streaming it settles into a
/// quiet "已思考 N 秒" header. The shimmer is a single ShaderMask sweep (the
/// handoff's "Text Shimmer"), one repaint-isolated ticker, and it stops
/// entirely under reduce-motion.
class AiActivityIndicator extends StatefulWidget {
  const AiActivityIndicator({
    super.key,
    required this.phase,
    required this.elapsed,
    this.thinking = true,
  });

  /// Kept for screen readers; the visible label is always "Thinking".
  final String phase;
  final Duration elapsed;

  /// False once answer text is streaming.
  final bool thinking;

  @override
  State<AiActivityIndicator> createState() => _AiActivityIndicatorState();
}

class _AiActivityIndicatorState extends State<AiActivityIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );
  Duration? _frozen;

  void _sync() {
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (widget.thinking && !reduced) {
      if (!_sweep.isAnimating) _sweep.repeat();
    } else {
      _sweep.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(AiActivityIndicator old) {
    super.didUpdateWidget(old);
    if (old.thinking && !widget.thinking) _frozen = widget.elapsed;
    if (widget.thinking) _frozen = null;
    _sync();
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  static String _seconds(Duration d) {
    final s = d.isNegative ? 0 : d.inSeconds;
    if (s < 60) return '$s 秒';
    return '${s ~/ 60} 分 ${s % 60} 秒';
  }

  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final elapsed = _frozen ?? widget.elapsed;
    final base = TextStyle(
      fontSize: 14,
      height: 1.4,
      fontWeight: FontWeight.w500,
      color: palette.muted,
      letterSpacing: .1,
    );
    final reduced = MediaQuery.disableAnimationsOf(context);

    Widget thinkingLabel = Text('Thinking', style: base);
    if (!reduced) {
      thinkingLabel = AnimatedBuilder(
        animation: _sweep,
        child: thinkingLabel,
        builder: (context, child) {
          // A soft highlight band travels left → right across the word.
          final t = Curves.easeInOut.transform(_sweep.value);
          final centre = -0.6 + 2.2 * t;
          return ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (rect) => LinearGradient(
              colors: [
                palette.muted.withValues(alpha: .55),
                palette.ink,
                palette.muted.withValues(alpha: .55),
              ],
              stops: [
                (centre - .35).clamp(0.0, 1.0),
                centre.clamp(0.0, 1.0),
                (centre + .35).clamp(0.0, 1.0),
              ],
            ).createShader(rect),
            child: child,
          );
        },
      );
    }

    final live = Row(
      key: const ValueKey('thinking'),
      mainAxisSize: MainAxisSize.min,
      children: [
        RepaintBoundary(child: thinkingLabel),
        const SizedBox(width: 8),
        AiSoftSwitcher(
          duration: const Duration(milliseconds: 220),
          child: Text(
            _seconds(elapsed),
            key: ValueKey(elapsed.inSeconds),
            style: base.copyWith(
              fontSize: 12.5,
              color: palette.muted.withValues(alpha: .8),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );

    final done = Row(
      key: const ValueKey('done'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.auto_awesome_rounded, size: 13, color: palette.muted),
        const SizedBox(width: 6),
        Text(
          '已思考 ${_seconds(elapsed)}',
          style: base.copyWith(
            fontSize: 12.5,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );

    return Semantics(
      label: widget.thinking
          ? '正在思考，已用 ${_seconds(elapsed)}'
          : '已思考 ${_seconds(elapsed)}',
      liveRegion: false,
      child: ExcludeSemantics(
        child: Align(
          alignment: Alignment.centerLeft,
          child: AnimatedSwitcher(
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, a) =>
                FadeTransition(opacity: a, child: child),
            child: widget.thinking ? live : done,
          ),
        ),
      ),
    );
  }
}
