import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../p2_palette.dart';
import 'ai_ui_protocol.dart';

/// A bounded native chart. Selection is local and never invokes an AI/tool call.
class AiUiChart extends StatefulWidget {
  const AiUiChart({super.key, required this.node});
  final AiUiNode node;
  @override
  State<AiUiChart> createState() => _AiUiChartState();
}

class _AiUiChartState extends State<AiUiChart> {
  int? _selected;

  @override
  void didUpdateWidget(covariant AiUiChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Stream/parent rebuilds preserve selection for the same dataset. A new
    // chart resets it so that an unrelated item is never announced as selected.
    if (oldWidget.node.type != widget.node.type ||
        !listEquals(_rows(oldWidget.node), _rows(widget.node))) {
      _selected = null;
    }
  }

  List<(String, num)> _rows(AiUiNode node) => [
    for (final item in node.data['items'] as List)
      ((item as Map)['label'] as String, item['value'] as num),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final rows = _rows(widget.node);
    final values = rows.map((row) => row.$2.toDouble()).toList();
    final unit = widget.node.data['unit'] as String? ?? '';
    final total = values.fold<double>(0, (a, b) => a + b);
    final colors = _chartColors(palette);
    final selected = _selected;
    final bodyStyle = TextStyle(fontSize: 14, height: 1.45, color: palette.ink);
    String valueText(num value) =>
        '${_exact(value)}${unit.isEmpty ? '' : ' $unit'}';

    Widget item(int i) => MergeSemantics(
      key: ValueKey('chart-semantics-$i'),
      child: Semantics(
        label: '${rows[i].$1}，${valueText(rows[i].$2)}',
        button: true,
        selected: selected == i,
        child: TextButton(
          key: ValueKey('chart-item-$i'),
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll(
              Size(double.infinity, 48),
            ),
            padding: const WidgetStatePropertyAll(EdgeInsets.all(12)),
            foregroundColor: WidgetStatePropertyAll(palette.ink),
            backgroundColor: WidgetStatePropertyAll(
              selected == i ? palette.selected : palette.inset,
            ),
            overlayColor: WidgetStatePropertyAll(
              palette.primary.withValues(alpha: .10),
            ),
            side: WidgetStateProperty.resolveWith(
              (states) => BorderSide(
                color: states.contains(WidgetState.focused) || selected == i
                    ? palette.primary
                    : palette.line,
                width: states.contains(WidgetState.focused) ? 2 : 1,
              ),
            ),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          onPressed: () => setState(() => _selected = i),
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 5, right: 10),
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: widget.node.type == 'line'
                              ? palette.primary
                              : colors[i % colors.length],
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text('${i + 1}. ${rows[i].$1}', style: bodyStyle),
                    ),
                    if (selected == i)
                      Padding(
                        padding: const EdgeInsets.only(left: 8, top: 2),
                        child: Icon(
                          Icons.check_circle_outline_rounded,
                          size: 18,
                          color: palette.primary,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${valueText(rows[i].$2)}${widget.node.type == 'donut' && total > 0 ? ' · ${(values[i] / total * 100).toStringAsFixed(1)}%' : ''}',
                  style: bodyStyle.copyWith(fontWeight: FontWeight.w600),
                ),
                if (widget.node.type == 'bars') ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 8,
                    child: CustomPaint(
                      painter: _BarPainter(
                        value: values[i],
                        maximum: values.fold<double>(0, math.max),
                        color: colors[i % colors.length],
                        track: palette.line,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: selected == null ? Colors.transparent : palette.selected,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Semantics(
              liveRegion: true,
              child: Text(
                selected == null
                    ? '点选图表或项目查看数值'
                    : '已选择：${rows[selected].$1} · ${valueText(rows[selected].$2)}',
                style: bodyStyle.copyWith(
                  fontWeight: selected == null
                      ? FontWeight.w400
                      : FontWeight.w600,
                  fontSize: selected == null ? 12 : 14,
                  color: selected == null ? palette.muted : palette.ink,
                ),
              ),
            ),
          ),
          if (widget.node.type == 'line') ...[
            const SizedBox(height: 16),
            _LinePlot(
              values: values,
              palette: palette,
              selected: selected,
              unit: unit,
              onSelected: (index) => setState(() => _selected = index),
            ),
          ],
          if (widget.node.type == 'donut') ...[
            const SizedBox(height: 16),
            Center(
              child: SizedBox.square(
                dimension: 176,
                child: ExcludeSemantics(
                  child: GestureDetector(
                    key: const ValueKey('ai-donut-plot'),
                    excludeFromSemantics: true,
                    onTapUp: (detail) {
                      final offset =
                          detail.localPosition - const Offset(88, 88);
                      if (total <= 0 ||
                          offset.distance < 50 ||
                          offset.distance > 88) {
                        return;
                      }
                      final angle =
                          (math.atan2(offset.dy, offset.dx) + math.pi / 2) %
                          (2 * math.pi);
                      var end = 0.0;
                      for (var i = 0; i < values.length; i++) {
                        end += values[i] / total * 2 * math.pi;
                        if (angle <= end) {
                          setState(() => _selected = i);
                          break;
                        }
                      }
                    },
                    child: CustomPaint(
                      painter: _DonutPainter(
                        values,
                        colors,
                        palette.line,
                        selected,
                      ),
                      child: Center(
                        child: Text(
                          total == 0
                              ? '暂无占比'
                              : selected == null
                              ? '合计 ${_exact(total)}'
                              : '${(values[selected] / total * 100).toStringAsFixed(1)}%',
                          style: bodyStyle.copyWith(color: palette.muted),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '合计：${valueText(total)}',
              style: bodyStyle.copyWith(fontWeight: FontWeight.w600),
            ),
            if (total == 0)
              Text(
                '暂无占比，所有数值均为 0',
                style: bodyStyle.copyWith(color: palette.muted),
              ),
          ],
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, limits) {
              final columns =
                  widget.node.type != 'bars' &&
                      limits.maxWidth >= 260 &&
                      MediaQuery.textScalerOf(context).scale(14) < 22
                  ? 2
                  : 1;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < rows.length; i++)
                    SizedBox(
                      width: (limits.maxWidth - 8 * (columns - 1)) / columns,
                      child: item(i),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

String _exact(num value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toString();

String _axis(double value) {
  final magnitude = value.abs();
  if (magnitude >= 1e8) return '${_short(value / 1e8)}亿';
  if (magnitude >= 1e4) return '${_short(value / 1e4)}万';
  return _short(value);
}

String _short(double value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.abs() < .01 && value != 0
    ? value.toStringAsExponential(1)
    : value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

// Six restrained hues, adapted to the palette's brightness. Text always uses
// ink/muted; ordinal labels keep categories identifiable without color.
List<Color> _chartColors(P2Palette palette) => [
  palette.primary,
  for (final hue in [153.0, 34.0, 274.0, 344.0, 186.0])
    HSLColor.fromAHSL(
      1,
      hue,
      palette.dark ? .46 : .48,
      palette.dark ? .69 : .38,
    ).toColor(),
];

class _LinePlot extends StatelessWidget {
  const _LinePlot({
    required this.values,
    required this.palette,
    required this.unit,
    required this.onSelected,
    this.selected,
  });
  final List<double> values;
  final P2Palette palette;
  final String unit;
  final ValueChanged<int> onSelected;
  final int? selected;

  @override
  Widget build(BuildContext context) {
    var minimum = math.min(0.0, values.reduce(math.min));
    var maximum = math.max(0.0, values.reduce(math.max));
    if (minimum == maximum) maximum = minimum + 1;
    final middle = (minimum + maximum) / 2;
    final style = TextStyle(fontSize: 12, height: 1.2, color: palette.muted);
    final labels = [_axis(maximum), _axis(middle), _axis(minimum)];
    final scaler = MediaQuery.textScalerOf(context);
    final axisWidth = labels
        .map((label) {
          final painter = TextPainter(
            text: TextSpan(text: label, style: style),
            textDirection: Directionality.of(context),
            textScaler: scaler,
          )..layout();
          return painter.width;
        })
        .reduce(math.max);
    final height = math.max(160.0, scaler.scale(12) * 6);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(unit.isEmpty ? '数值' : '数值（$unit）', style: style),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: axisWidth,
              height: height,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final label in labels) Text(label, style: style),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: height,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: scaler.scale(12) * .6,
                  ),
                  child: ExcludeSemantics(
                    child: LayoutBuilder(
                      builder: (context, limits) => GestureDetector(
                        key: const ValueKey('ai-line-plot'),
                        excludeFromSemantics: true,
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (detail) {
                          final ratio =
                              ((detail.localPosition.dx - 8) /
                                      (limits.maxWidth - 16).clamp(
                                        1,
                                        double.infinity,
                                      ))
                                  .clamp(0.0, 1.0);
                          onSelected((ratio * (values.length - 1)).round());
                        },
                        child: CustomPaint(
                          painter: _LinePainter(
                            values,
                            minimum,
                            maximum,
                            palette.primary,
                            palette.line,
                            palette.surface,
                            selected,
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
        Padding(
          padding: EdgeInsets.only(left: axisWidth + 10),
          child: Row(
            mainAxisAlignment: values.length == 1
                ? MainAxisAlignment.center
                : MainAxisAlignment.spaceBetween,
            children: [
              Text('1', style: style),
              if (values.length > 1) Text('${values.length}', style: style),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text('横轴序号对应下方项目', style: style),
      ],
    );
  }
}

class _BarPainter extends CustomPainter {
  const _BarPainter({
    required this.value,
    required this.maximum,
    required this.color,
    required this.track,
  });
  final double value, maximum;
  final Color color, track;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(4)),
      Paint()..color = track,
    );
    if (maximum <= 0 || value <= 0) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, size.width * value / maximum, size.height),
        const Radius.circular(4),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _BarPainter old) =>
      value != old.value ||
      maximum != old.maximum ||
      color != old.color ||
      track != old.track;
}

class _LinePainter extends CustomPainter {
  const _LinePainter(
    this.values,
    this.minimum,
    this.maximum,
    this.color,
    this.grid,
    this.surface,
    this.selected,
  );
  final List<double> values;
  final double minimum, maximum;
  final Color color, grid, surface;
  final int? selected;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 16 || size.height <= 16) return;
    final rect = Rect.fromLTWH(8, 0, size.width - 16, size.height);
    double y(double value) =>
        rect.bottom - (value - minimum) / (maximum - minimum) * rect.height;
    final rule = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final position = rect.top + rect.height * i / 2;
      canvas.drawLine(
        Offset(rect.left, position),
        Offset(rect.right, position),
        rule,
      );
    }
    canvas.drawLine(
      Offset(rect.left, y(0)),
      Offset(rect.right, y(0)),
      Paint()
        ..color = color.withValues(alpha: .5)
        ..strokeWidth = 1,
    );
    final points = [
      for (var i = 0; i < values.length; i++)
        Offset(
          values.length == 1
              ? rect.center.dx
              : rect.left + i * rect.width / (values.length - 1),
          y(values[i]),
        ),
    ];
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    if (points.length > 1) {
      final area = Path.from(path)
        ..lineTo(points.last.dx, y(0))
        ..lineTo(points.first.dx, y(0))
        ..close();
      canvas.drawPath(area, Paint()..color = color.withValues(alpha: .08));
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round,
      );
    }
    for (var i = 0; i < points.length; i++) {
      if (selected == i) {
        canvas.drawCircle(
          points[i],
          9,
          Paint()..color = color.withValues(alpha: .18),
        );
      }
      canvas.drawCircle(
        points[i],
        selected == i ? 5 : 4,
        Paint()..color = color,
      );
      canvas.drawCircle(points[i], 2, Paint()..color = surface);
    }
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) =>
      !listEquals(values, old.values) ||
      minimum != old.minimum ||
      maximum != old.maximum ||
      color != old.color ||
      grid != old.grid ||
      surface != old.surface ||
      selected != old.selected;
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter(this.values, this.colors, this.track, this.selected);
  final List<double> values;
  final List<Color> colors;
  final Color track;
  final int? selected;
  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (a, b) => a + b);
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: math.min(size.width, size.height) / 2 - 14,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 20;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = track);
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = values[i] / total * math.pi * 2;
      if (sweep == 0) continue;
      final gap = math.min(.035, sweep * .12);
      canvas.drawArc(
        rect,
        start + gap / 2,
        sweep - gap,
        false,
        paint
          ..color = colors[i % colors.length]
          ..strokeWidth = selected == i ? 26 : 20,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      !listEquals(values, old.values) ||
      !listEquals(colors, old.colors) ||
      track != old.track ||
      selected != old.selected;
}
