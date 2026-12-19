import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../p2_liquid_glass.dart';
import '../p2_motion.dart';
import '../p2_palette.dart';
import '../p2_visual.dart';
import 'ai_controller.dart';
import 'ai_orb_layout.dart';

class AiOrbPositionPage extends StatefulWidget {
  const AiOrbPositionPage({super.key, required this.ai});
  final AiController ai;
  @override
  State<AiOrbPositionPage> createState() => _OrbPositionState();
}

class _OrbPositionState extends State<AiOrbPositionPage> {
  Offset? _drag;
  bool _saving = false;
  bool get _editable =>
      widget.ai.ready && !widget.ai.busy && !widget.ai.configuring && !_saving;
  Future<void> _save(bool right, double fraction) async {
    if (!_editable) return;
    setState(() => _saving = true);
    try {
      await widget.ai.configure(right: right, orbFraction: fraction);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('位置未保存，请稍后重试。')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _drag = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.ai,
    builder: (context, _) {
      final ai = widget.ai,
          p = P2Palette.of(context),
          media = MediaQuery.of(context);
      final reduce = media.disableAnimations;
      // Use the real viewport, including its safe areas, as simulation space.
      final layout = AiOrbLayout(media.size, media.padding);
      final logical = _drag ?? layout.position(ai.right, ai.orbFraction);
      return P2BrandedScaffold(
        title: '助手位置调节',
        onBack: () => Navigator.pop(context),
        body: P2PageList(
          padding: const EdgeInsets.fromLTRB(
            18,
            p2BackToolbarExtent + 8,
            18,
            32,
          ),
          children: [
            const P2PageIntro(
              eyebrow: '悬浮球',
              title: '放在顺手的位置',
              description: '直接拖动预览中的助手，松手后自动保存。',
            ),
            const SizedBox(height: 20),
            P2FormSection(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '位置预览',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        _saving
                            ? '正在保存…'
                            : '靠${ai.right ? '右' : '左'} · ${ai.orbFraction < .33 ? '偏上' : ai.orbFraction > .67 ? '偏下' : '居中'}',
                        style: TextStyle(fontSize: 12, color: p.muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 340,
                        maxHeight: 470,
                      ),
                      child: AspectRatio(
                        aspectRatio: media.size.aspectRatio,
                        child: LayoutBuilder(
                          builder: (context, c) {
                            final scale = math.min(
                              c.maxWidth / media.size.width,
                              c.maxHeight / media.size.height,
                            );
                            final center =
                                (logical + const Offset(28, 28)) * scale;
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(24),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: p.background,
                                  border: Border.all(color: p.line),
                                  borderRadius: BorderRadius.circular(24),
                                ),
                                child: Stack(
                                  key: const Key('ai-position-preview'),
                                  children: [
                                    const Positioned.fill(
                                      child: IgnorePointer(
                                        child: ExcludeSemantics(
                                          child: _HomeDiagram(),
                                        ),
                                      ),
                                    ),
                                    AnimatedPositioned(
                                      duration: _drag != null || reduce
                                          ? Duration.zero
                                          : P2Motion.settle,
                                      curve: P2Motion.arrival,
                                      left: center.dx - 28,
                                      top: center.dy - 28,
                                      width: 56,
                                      height: 56,
                                      child: Semantics(
                                        label: '拖动助手位置',
                                        value:
                                            '${ai.right ? '右侧' : '左侧'}，${(ai.orbFraction * 100).round()}%',
                                        child: GestureDetector(
                                          key: const Key('ai-position-handle'),
                                          behavior: HitTestBehavior.opaque,
                                          onPanStart: _editable
                                              ? (_) => setState(
                                                  () => _drag = logical,
                                                )
                                              : null,
                                          onPanUpdate: _editable
                                              ? (d) => setState(
                                                  () => _drag = layout.clamp(
                                                    (_drag ?? logical) +
                                                        d.delta / scale,
                                                  ),
                                                )
                                              : null,
                                          onPanCancel: () =>
                                              setState(() => _drag = null),
                                          onPanEnd: _editable
                                              ? (_) => unawaited(
                                                  _save(
                                                    layout.rightOf(
                                                      _drag ?? logical,
                                                    ),
                                                    layout.fractionOf(
                                                      _drag ?? logical,
                                                    ),
                                                  ),
                                                )
                                              : null,
                                          child: AnimatedScale(
                                            scale: _drag != null && !reduce
                                                ? 1.08
                                                : 1,
                                            duration: reduce
                                                ? Duration.zero
                                                : const Duration(
                                                    milliseconds: 140,
                                                  ),
                                            curve: P2Motion.arrival,
                                            child: Center(
                                              child: SizedBox.square(
                                                dimension: 44,
                                                child: P2LiquidGlass(
                                                  radius: 22,
                                                  interactive: false,
                                                  child: Icon(
                                                    Icons.auto_awesome_rounded,
                                                    size: 24,
                                                    color: p.primary,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '预览为页面示意，位置与实际悬浮球同步。',
                    style: TextStyle(fontSize: 12, height: 1.6, color: p.muted),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final (icon, label, right, fraction) in [
                        (Icons.west_rounded, '靠左', false, ai.orbFraction),
                        (Icons.east_rounded, '靠右', true, ai.orbFraction),
                        (
                          Icons.north_rounded,
                          '上移',
                          ai.right,
                          (ai.orbFraction - .1).clamp(0.0, 1.0),
                        ),
                        (
                          Icons.south_rounded,
                          '下移',
                          ai.right,
                          (ai.orbFraction + .1).clamp(0.0, 1.0),
                        ),
                      ])
                        OutlinedButton.icon(
                          onPressed: _editable
                              ? () => _save(right, fraction)
                              : null,
                          icon: Icon(icon, size: 17),
                          label: Text(label),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    key: const Key('ai-position-reset'),
                    onPressed: _editable ? () => _save(true, 1) : null,
                    icon: const Icon(Icons.restart_alt_rounded),
                    label: const Text('恢复默认位置'),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Static, proportional shapes stay cheap and bounded in portrait and landscape.
class _HomeDiagram extends StatelessWidget {
  const _HomeDiagram();
  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _HomeDiagramPainter(P2Palette.of(context)));
}

class _HomeDiagramPainter extends CustomPainter {
  const _HomeDiagramPainter(this.p);
  final P2Palette p;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    void box(
      double x,
      double y,
      double width,
      double height,
      Color color, [
      double radius = 8,
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, width, height),
          Radius.circular(radius),
        ),
        Paint()..color = color,
      );
    }

    box(w * .07, h * .05, w * .1, 3, p.muted);
    box(w * .84, h * .05, w * .09, 4, p.muted);
    final title = TextPainter(
      text: TextSpan(
        text: '今天',
        style: TextStyle(
          fontSize: (h * .055).clamp(12.0, 22.0),
          fontWeight: FontWeight.w700,
          color: p.ink,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: w * .8);
    title.paint(canvas, Offset(w * .07, h * .12));
    for (var i = 0; i < 3; i++) {
      final y =
          h *
          (i == 0
              ? .25
              : i == 1
              ? .48
              : .63);
      box(
        w * .06,
        y,
        w * .88,
        h * (i == 0 ? .18 : .11),
        i == 0 ? p.selected : p.surface,
        12,
      );
      box(
        w * .11,
        y + h * .045,
        w * (i == 0 ? .35 : .5),
        5,
        p.primary.withValues(alpha: .22),
        3,
      );
    }
    box(w * .06, h * .85, w * .88, h * .09, p.surface, 24);
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(
        Offset(w * (.23 + i * .27), h * .895),
        math.min(5, h * .02),
        Paint()..color = p.muted,
      );
    }
    box(w * .38, h * .97, w * .24, 3, p.muted.withValues(alpha: .4), 3);
  }

  @override
  bool shouldRepaint(_HomeDiagramPainter old) => p != old.p;
}
