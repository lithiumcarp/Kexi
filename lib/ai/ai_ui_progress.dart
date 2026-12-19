import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../p2_palette.dart';
import 'ai_ui_protocol.dart';

/// Ring / bar progress (R12). Values grow from zero with a staggered
/// ease-out on first appearance only; reduce-motion shows them at rest.
class AiUiProgress extends StatefulWidget {
  const AiUiProgress({super.key, required this.node});
  final AiUiNode node;
  @override
  State<AiUiProgress> createState() => _AiUiProgressState();
}

class _AiUiProgressState extends State<AiUiProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _grow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _grow.value = 1;
    } else if (_grow.value == 0 && !_grow.isAnimating) {
      _grow.forward();
    }
  }

  @override
  void dispose() {
    _grow.dispose();
    super.dispose();
  }

  static List<Color> colors(P2Palette p) => [
    p.primary,
    for (final hue in [153.0, 34.0, 274.0, 344.0, 186.0])
      HSLColor.fromAHSL(1, hue, p.dark ? .46 : .5, p.dark ? .66 : .42)
          .toColor(),
  ];

  static String _num(num v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  double _stagger(int i, int n) {
    final start = n <= 1 ? 0.0 : .28 * i / (n - 1);
    final t = ((_grow.value - start) / (1 - .28)).clamp(0.0, 1.0);
    return Curves.easeOutCubic.transform(t);
  }

  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final items = (widget.node.data['items'] as List).cast<Map>();
    final unit = widget.node.data['unit'] as String? ?? '';
    final ring = widget.node.data['style'] == 'ring';
    final cs = colors(palette);
    final track = palette.ink.withValues(alpha: palette.dark ? .12 : .07);

    String label(Map item) {
      final v = item['value'] as num, max = item['max'] as num;
      if (max == 100 && unit.isEmpty) return '${_num(v)}%';
      return '${_num(v)}/${_num(max)}${unit.isEmpty ? '' : ' $unit'}';
    }

    double frac(Map item) =>
        ((item['value'] as num) / (item['max'] as num)).clamp(0.0, 1.0)
            .toDouble();

    return Semantics(
      container: true,
      label: items
          .map((i) => '${i['label']} ${label(i)}')
          .join('，'),
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _grow,
          builder: (context, _) {
            if (ring) {
              return Wrap(
                spacing: 16,
                runSpacing: 14,
                alignment: WrapAlignment.spaceEvenly,
                children: [
                  for (var i = 0; i < items.length; i++)
                    SizedBox(
                      width: 92,
                      child: Column(
                        children: [
                          SizedBox.square(
                            dimension: 84,
                            child: CustomPaint(
                              painter: _RingPainter(
                                frac(items[i]) * _stagger(i, items.length),
                                cs[i % cs.length],
                                track,
                              ),
                              child: Center(
                                child: Text(
                                  '${(frac(items[i]) * 100 * _stagger(i, items.length)).round()}%',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                    color: palette.ink,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            items[i]['label'] as String,
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: palette.ink,
                            ),
                          ),
                          if (!(items[i]['max'] == 100 && unit.isEmpty))
                            Text(
                              label(items[i]),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: palette.muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              );
            }
            return Column(
              children: [
                for (var i = 0; i < items.length; i++)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: i == items.length - 1 ? 0 : 14,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                items[i]['label'] as String,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: palette.ink,
                                ),
                              ),
                            ),
                            Text(
                              label(items[i]),
                              style: TextStyle(
                                fontSize: 12.5,
                                color: palette.muted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: SizedBox(
                            height: 9,
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: ColoredBox(color: track),
                                ),
                                FractionallySizedBox(
                                  widthFactor:
                                      frac(items[i]) *
                                      _stagger(i, items.length),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(99),
                                      color: cs[i % cs.length],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (items[i]['detail'] != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            items[i]['detail'] as String,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: palette.muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.value, this.color, this.track);
  final double value;
  final Color color, track;
  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 9.0;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: math.min(size.width, size.height) / 2 - stroke / 2,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = track);
    if (value <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * value,
      false,
      paint..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}
