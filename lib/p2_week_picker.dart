import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'domain/models.dart';
import 'p2_popup.dart';

Future<int?> showP2WeekPicker({
  required BuildContext context,
  required Rect anchor,
  required TeachingTerm term,
  required int viewedWeek,
  required int? currentWeek,
}) => showP2AnchoredPopup<int>(
  context: context,
  anchor: anchor,
  label: '选择教学周',
  maxHeight: 340,
  fillHeight: true,
  surfaceKey: const Key('p2-week-picker-panel'),
  builder: (context) => _WeekChoices(
    term: term,
    viewedWeek: viewedWeek,
    currentWeek: currentWeek,
  ),
);

class _WeekChoices extends StatefulWidget {
  const _WeekChoices({
    required this.term,
    required this.viewedWeek,
    required this.currentWeek,
  });
  final TeachingTerm term;
  final int viewedWeek;
  final int? currentWeek;
  @override
  State<_WeekChoices> createState() => _WeekChoicesState();
}

class _WeekChoicesState extends State<_WeekChoices> {
  ScrollController? _scroll;
  int? _columns;
  double? _viewportHeight, _cellExtent;
  bool _closing = false;
  void _close(int? week) {
    if (_closing) return;
    _closing = true;
    Navigator.of(context).pop<int>(week);
  }

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '选择教学周',
                  style: theme.textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: '关闭周次选择',
                onPressed: () => _close(null),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              widget.currentWeek == null
                  ? '共 ${widget.term.totalWeeks} 周 · 当前不在教学学期'
                  : '共 ${widget.term.totalWeeks} 周 · 本周第 ${widget.currentWeek} 周',
              style: theme.textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
                final columns = (box.maxWidth / (96 * scale)).floor().clamp(
                  1,
                  4,
                );
                final textWidth =
                    (box.maxWidth - 8 * (columns - 1)) / columns - 12;
                double measure(String text, double size) {
                  final painter = TextPainter(
                    text: TextSpan(
                      text: text,
                      style: theme.textTheme.labelLarge!.copyWith(
                        fontSize: size,
                      ),
                    ),
                    textScaler: MediaQuery.textScalerOf(context),
                    textDirection: Directionality.of(context),
                  )..layout(maxWidth: textWidth);
                  final height = painter.height;
                  painter.dispose();
                  return height;
                }

                final extent = math.max(
                  74.0,
                  measure('第 ${widget.term.totalWeeks} 周', 14) +
                      measure('12/31–12/31', 11) +
                      measure('本周 · 查看中', 11) +
                      24,
                );
                final rows = (widget.term.totalWeeks / columns).ceil();
                final maxScroll = math.max(
                  0.0,
                  rows * (extent + 8) - 8 - box.maxHeight,
                );
                final initial =
                    (((widget.viewedWeek - 1) ~/ columns) * (extent + 8) -
                            (box.maxHeight - extent) / 2)
                        .clamp(0.0, maxScroll);
                _scroll ??= ScrollController(initialScrollOffset: initial);
                if (_columns != null &&
                    (_columns != columns ||
                        _viewportHeight != box.maxHeight ||
                        _cellExtent != extent)) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && _scroll!.hasClients) {
                      _scroll!.jumpTo(initial);
                    }
                  });
                }
                _columns = columns;
                _viewportHeight = box.maxHeight;
                _cellExtent = extent;
                return GridView.builder(
                  key: const Key('p2-week-picker-grid'),
                  controller: _scroll,
                  padding: EdgeInsets.zero,
                  itemCount: widget.term.totalWeeks,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisExtent: extent,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemBuilder: (context, index) {
                    final week = index + 1,
                        monday = widget.term.mondayOfWeek(week),
                        end = monday.addDays(6);
                    final dates =
                        '${monday.month}/${monday.day}–${end.month}/${end.day}';
                    final current = week == widget.currentWeek,
                        viewed = week == widget.viewedWeek;
                    final status = viewed
                        ? (current ? '本周 · 查看中' : '查看中')
                        : current
                        ? '本周'
                        : '';
                    return Semantics(
                      button: true,
                      selected: viewed,
                      excludeSemantics: true,
                      label:
                          '第 $week 周，$dates${status.isEmpty ? '' : '，$status'}',
                      onTap: () => _close(week),
                      child: TextButton(
                        key: Key('week-choice-$week'),
                        onPressed: () => _close(week),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 8,
                          ),
                          foregroundColor: theme.colorScheme.onSurface,
                          backgroundColor: viewed
                              ? theme.colorScheme.primary.withValues(alpha: .14)
                              : theme.colorScheme.surface.withValues(
                                  alpha: .15,
                                ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: theme.colorScheme.primary.withValues(
                                alpha: current
                                    ? .55
                                    : viewed
                                    ? .3
                                    : .10,
                              ),
                            ),
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '第 $week 周',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: viewed || current
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(dates, style: const TextStyle(fontSize: 11)),
                            const SizedBox(height: 3),
                            Text(
                              status,
                              style: TextStyle(
                                fontSize: 11,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
