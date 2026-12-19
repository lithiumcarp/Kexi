import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../domain/calendar.dart';
import '../domain/occurrence_resolver.dart';
import '../p2_forms.dart' show p2Weekdays;
import '../p2_palette.dart';
import 'day_editor.dart' show DayEditorOps;
import 'r11_tokens.dart';
import '../r12/ink.dart';

/// Read-only single-day time axis for the 课表 tab. It renders the same
/// resolved occurrences as every other consumer; overlapping courses sit side
/// by side (never hidden). Cards come from [cardBuilder] so detail opening and
/// the shared-element return reuse the existing course-card transition.
class R11DayTimeline extends StatelessWidget {
  const R11DayTimeline({
    super.key,
    required this.date,
    required this.items,
    required this.cardBuilder,
    this.onEdit,
    this.iconKeyOf,
    this.groupCardBuilder,
    this.cancelled = const [],
    this.onRestore,
  });

  /// R13: classes cancelled for this day, drawn as faded dashed placeholders
  /// at their original time; tapping one calls [onRestore].
  final List<ResolvedOccurrence> cancelled;
  final void Function(ResolvedOccurrence item)? onRestore;

  /// R13: builds a merged block with every period it stands for, so edits
  /// from it reach all of them. Falls back to [cardBuilder] when null.
  final Widget Function(List<ResolvedOccurrence> group, String tag)?
  groupCardBuilder;

  /// R12d: the course's chosen icon key (null = guess from the title).
  final String? Function(String courseId)? iconKeyOf;
  final CalendarDate date;
  final List<ResolvedOccurrence> items;
  final Widget Function(ResolvedOccurrence item, String tag) cardBuilder;
  final VoidCallback? onEdit;

  // R13: 1.12 -> 1.4 so a 45-minute block holds title, room and time.
  static const _px = 1.4;
  static const _cardInset = 4.0;

  /// Stretch short intervals enough to fit the card and its breathing room.
  /// Hour lines, live courses and cancelled placeholders share the same scale.
  static Map<int, double> _axisOffsets(
    int first,
    int last,
    List<({int start, int end, double minHeight})> blocks,
  ) {
    final minutes = <int>{
      for (var hour = first; hour <= last; hour += 60) hour,
      for (final block in blocks) ...[block.start, block.end],
    }.toList()..sort();
    final offsets = {minutes.first: 0.0};
    var y = 0.0;
    for (var i = 1; i < minutes.length; i++) {
      final start = minutes[i - 1], end = minutes[i];
      var rate = _px;
      for (final block in blocks) {
        if (block.start < end && block.end > start) {
          rate = math.max(
            rate,
            (block.minHeight + 2 * _cardInset) / (block.end - block.start),
          );
        }
      }
      y += (end - start) * rate;
      offsets[end] = y;
    }
    return offsets;
  }

  /// R12c: back-to-back periods of the same course (same room, gap ≤ 15 min)
  /// read as one block — "经济数学1 · 2 节" — instead of a stack of identical
  /// cards touching each other (device report: 过于拥挤).
  static List<(ResolvedOccurrence, int, int)> merge(
    List<ResolvedOccurrence> items,
  ) => [
    for (final g in mergeGroups(items)) (g.first, g.last.endMinute, g.length),
  ];

  /// The same grouping with every member kept (R13: edits reach them all).
  static List<List<ResolvedOccurrence>> mergeGroups(
    List<ResolvedOccurrence> items,
  ) {
    final sorted = [...items]
      ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
    final out = <List<ResolvedOccurrence>>[];
    for (final o in sorted) {
      if (out.isNotEmpty) {
        final group = out.last;
        final head = group.first;
        final end = group.last.endMinute;
        if (head.courseId == o.courseId &&
            (head.room ?? '') == (o.room ?? '') &&
            o.startMinute >= end &&
            o.startMinute - end <= 15) {
          group.add(o);
          continue;
        }
      }
      out.add([o]);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (items.isEmpty && cancelled.isEmpty) {
      return Container(
        key: const Key('r11-day-empty'),
        padding: const EdgeInsets.all(R11Tokens.cardPadding),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(R11Tokens.radiusCard),
          border: Border.all(color: palette.line, width: .8),
        ),
        child: Row(
          children: [
            // R12d: a slow breathing sun on a free day (flutter_animate).
            reduced
                ? Icon(Icons.wb_sunny_rounded, color: palette.muted)
                : Icon(Icons.wb_sunny_rounded, color: palette.muted)
                      .animate(onPlay: (c) => c.repeat(reverse: true, count: 4))
                      .rotate(
                        begin: -.02,
                        end: .02,
                        duration: 2400.ms,
                        curve: Curves.easeInOutSine,
                      )
                      .scaleXY(
                        begin: .94,
                        end: 1.04,
                        duration: 2400.ms,
                        curve: Curves.easeInOutSine,
                      ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '${p2Weekdays[date.weekday - 1]}没有课程',
                style: TextStyle(color: palette.muted),
              ),
            ),
            if (onEdit != null)
              TextButton(onPressed: onEdit, child: const Text('去排课')),
          ],
        ),
      );
    }
    final span = [...items, ...cancelled];
    final first = (span.map((o) => o.startMinute).reduce(math.min) ~/ 60) * 60;
    final last =
        ((span.map((o) => o.endMinute).reduce(math.max) + 59) ~/ 60) * 60;
    final groups = mergeGroups(items);
    final scaler = MediaQuery.textScalerOf(context);
    final courseHeight = math.max(
      58.0,
      24 + scaler.scale(15) * 1.17 + scaler.scale(12) * 1.25,
    );
    final cancelledHeight = math.max(44.0, 16 + scaler.scale(13) * 1.3);
    final y = _axisOffsets(first, last, [
      for (final group in groups)
        (
          start: group.first.startMinute,
          end: group.last.endMinute,
          minHeight:
              courseHeight +
              (group.length - 1) * (scaler.scale(11) * 1.25 + 4) +
              (group.length > 1 ? scaler.scale(12) * 1.25 : 0),
        ),
      for (final occurrence in cancelled)
        (
          start: occurrence.startMinute,
          end: occurrence.endMinute,
          minHeight: cancelledHeight,
        ),
    ]);
    final lanes = DayEditorOps.lanes(items);
    final conflicts = <String>{};
    for (var i = 0; i < items.length; i++) {
      for (var j = i + 1; j < items.length; j++) {
        final a = items[i], b = items[j];
        if (a.startMinute < b.endMinute && b.startMinute < a.endMinute) {
          conflicts
            ..add(a.originId)
            ..add(b.originId);
        }
      }
    }
    final height = y[last]! + math.max(16.0, scaler.scale(11) * 1.4);
    return Container(
      key: const Key('r11-day-timeline'),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(R11Tokens.radiusCard),
        border: Border.all(color: palette.line, width: .8),
      ),
      padding: const EdgeInsets.fromLTRB(0, 8, 8, 8),
      child: LayoutBuilder(
        builder: (context, c) {
          final width = c.maxWidth - 52;
          return SizedBox(
            height: height,
            child: Stack(
              children: [
                for (var m = first; m <= last; m += 60)
                  Positioned(
                    top: y[m]!,
                    left: 0,
                    right: 0,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 48,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 10),
                            child: Text(
                              formatClock(m),
                              style: TextStyle(
                                fontSize: 11,
                                color: palette.muted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Container(height: .7, color: palette.line),
                        ),
                      ],
                    ),
                  ),
                // R13: cancelled placeholders sit under the live blocks.
                for (final o in cancelled)
                  Positioned(
                    key: ValueKey('day-off-${o.originId}'),
                    top: y[o.startMinute]! + _cardInset,
                    height:
                        y[o.endMinute]! - y[o.startMinute]! - 2 * _cardInset,
                    left: 52,
                    width: width - 4,
                    child: _CancelledSlot(
                      occurrence: o,
                      onTap: onRestore == null ? null : () => onRestore!(o),
                    ),
                  ),
                for (final (i, group) in groups.indexed)
                  () {
                    final o = group.first;
                    final end = group.last.endMinute;
                    final clash = group.any(
                      (g) => conflicts.contains(g.originId),
                    );
                    final (lane, lanesN) = lanes[o.originId] ?? (0, 1);
                    final w = width / lanesN;
                    return Positioned(
                      key: ValueKey('day-${o.originId}'),
                      top: y[o.startMinute]! + _cardInset,
                      height: y[end]! - y[o.startMinute]! - 2 * _cardInset,
                      left: 52 + lane * w,
                      width: w - 4,
                      child: _Arrive(
                        index: i,
                        reduced: reduced,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child:
                                  group.length > 1 && groupCardBuilder != null
                                  ? groupCardBuilder!(
                                      group,
                                      'day-${o.originId}',
                                    )
                                  : cardBuilder(o, 'day-${o.originId}'),
                            ),
                            // R12d: subject glyph, top-right, in the course's
                            // own hue darkened to a readable ink.
                            Positioned(
                              right: 10,
                              top: 10,
                              child: IgnorePointer(
                                child: _SubjectBadge(
                                  icon: R11SubjectIcons.of(
                                    iconKeyOf?.call(o.courseId),
                                    o.title,
                                  ),
                                  color: Color(o.colorValue ?? 0xFF6275AF),
                                ),
                              ),
                            ),
                            // R13: an overlap tints the block's edge instead
                            // of stacking a warning glyph on the badge.
                            if (clash)
                              Positioned.fill(
                                child: Semantics(
                                  label: '与其他课程时间重叠',
                                  child: IgnorePointer(
                                    child: DecoratedBox(
                                      key: ValueKey('day-clash-${o.originId}'),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: palette.danger,
                                          width: 1.6,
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
                  }(),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SubjectBadge extends StatelessWidget {
  const _SubjectBadge({required this.icon, required this.color});
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final ink = r12Ink(color, palette.surface);
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: .78),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 18, color: ink),
    );
  }
}

/// R12d: cards settle in one after another (30 ms apart, fade + 10 px rise,
/// a soft scale) whenever a day is shown. Plays once per mount; the day
/// switch remounts the timeline, so browsing days replays it.
class _Arrive extends StatelessWidget {
  const _Arrive({
    required this.index,
    required this.reduced,
    required this.child,
  });
  final int index;
  final bool reduced;
  final Widget child;
  @override
  Widget build(BuildContext context) => reduced
      ? child
      : child
            .animate(delay: (40 * index.clamp(0, 8)).ms)
            .fadeIn(duration: 260.ms, curve: Curves.easeOut)
            .moveY(
              begin: 10,
              end: 0,
              duration: 380.ms,
              curve: Curves.easeOutCubic,
            )
            .scaleXY(
              begin: .985,
              end: 1,
              duration: 380.ms,
              curve: Curves.easeOutCubic,
            );
}

/// R13: a cancelled class keeps its place in the day as a faded dashed
/// outline, so a "why is 10:00 empty" moment answers itself.
class _CancelledSlot extends StatelessWidget {
  const _CancelledSlot({required this.occurrence, this.onTap});
  final ResolvedOccurrence occurrence;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final hue = r12Ink(
      Color(occurrence.colorValue ?? 0xFF6275AF),
      palette.surface,
    );
    return Semantics(
      button: onTap != null,
      label:
          '${occurrence.title}，${formatClock(occurrence.startMinute)} 已停课'
          '${onTap == null ? '' : '，点按恢复'}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: CustomPaint(
          painter: _DashedOutline(color: palette.muted.withValues(alpha: .55)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: hue.withValues(alpha: .5),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    occurrence.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.muted,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.lineThrough,
                      decorationColor: palette.muted.withValues(alpha: .6),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  onTap == null ? '已停课' : '已停课 · 点按恢复',
                  style: TextStyle(color: palette.muted, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedOutline extends CustomPainter {
  const _DashedOutline({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.6),
          const Radius.circular(16),
        ),
      );
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        canvas.drawPath(
          metric.extractPath(d, math.min(d + 5, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_DashedOutline old) => old.color != color;
}
