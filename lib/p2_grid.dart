import 'dart:math' as math;

import 'p2_palette.dart';

import 'package:flutter/material.dart';

import 'domain/calendar.dart';
import 'domain/models.dart';
import 'domain/occurrence_resolver.dart';
import 'p2_forms.dart' show p2Weekdays;
import 'p2_visual.dart';

/// R11 week grid. Designed for a phone in portrait:
/// * consecutive periods of the same class merge into one tall block;
/// * empty weekend columns collapse (unless they hold today);
/// * no "+" in every empty cell: empty cells are calm and tappable;
/// * fixed row rhythm, narrow gutter (period number + start time);
/// * overlapping classes share the cell side by side, never hidden.
class P2WeekGrid extends StatefulWidget {
  const P2WeekGrid({
    super.key,
    required this.schedule,
    required this.week,
    required this.today,
    required this.onEmptyCell,
    required this.cardBuilder,
    this.groupCardBuilder,
  });

  /// R13: a merged block (same course back to back) with all its periods.
  final Widget Function(List<ResolvedOccurrence> group, String tag)?
  groupCardBuilder;
  final ScheduleSnapshot schedule;
  final int week;
  final CalendarDate today;
  final void Function(int weekday, String slotId) onEmptyCell;
  final Widget Function(ResolvedOccurrence occurrence, String tag) cardBuilder;

  @override
  State<P2WeekGrid> createState() => _P2WeekGridState();
}

class _P2WeekGridState extends State<P2WeekGrid> {
  bool _weekendOpen = false;

  ScheduleSnapshot get schedule => widget.schedule;
  int get week => widget.week;
  CalendarDate get today => widget.today;
  void Function(int weekday, String slotId) get onEmptyCell =>
      widget.onEmptyCell;
  Widget Function(ResolvedOccurrence occurrence, String tag) get cardBuilder =>
      widget.cardBuilder;

  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final monday = schedule.term!.mondayOfWeek(week);
    final todayDay = schedule.term!.weekOf(today) == week
        ? today.weekday
        : null;
    final occurrences = OccurrenceResolver(schedule).forTeachingWeek(week);
    final slots = [...schedule.periods]
      ..sort((a, b) => a.order.compareTo(b.order));
    if (slots.isEmpty) {
      if (occurrences.isEmpty) return const Text('本周没有课程');
      return Column(
        key: const Key('p2-week-free-time'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var offset = 0; offset < 7; offset++)
            if (occurrences.any(
              (item) => item.actualDate == monday.addDays(offset),
            )) ...[
              Padding(
                padding: EdgeInsets.only(top: offset == 0 ? 0 : 12, bottom: 8),
                child: Text(
                  p2Weekdays[offset],
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              for (final item in occurrences)
                if (item.actualDate == monday.addDays(offset))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: cardBuilder(item, 'week-free-${item.originId}'),
                  ),
            ],
        ],
      );
    }
    final placed = <int, List<_Block>>{};
    final unplaced = <ResolvedOccurrence>[];
    for (var day = 1; day <= 7; day++) {
      final items =
          occurrences
              .where((o) => o.actualDate == monday.addDays(day - 1))
              .toList()
            ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
      final blocks = <_Block>[];
      for (final item in items) {
        final span = _span(item, slots);
        if (span == null) {
          unplaced.add(item);
          continue;
        }
        // Merge with the previous block when it is the same class directly
        // before (连堂): one block, one tap target, much less noise.
        final last = blocks.isEmpty ? null : blocks.last;
        if (last != null &&
            last.items.last.courseId == item.courseId &&
            last.items.last.room == item.room &&
            last.last + 1 >= span.$1 &&
            last.last < span.$1 + 1) {
          last.items.add(item);
          last.last = math.max(last.last, span.$2);
          continue;
        }
        blocks.add(_Block([item], span.$1, span.$2));
      }
      _assignLanes(blocks);
      // More than three classes side by side become unreadable slivers;
      // list the rest below the grid instead.
      for (final b in blocks.where((b) => b.lane >= _maxLanes).toList()) {
        blocks.remove(b);
        unplaced.addAll(b.items);
      }
      for (final b in blocks) {
        b.lanes = math.min(b.lanes, _maxLanes);
      }
      placed[day] = blocks;
    }
    final days = [
      for (var day = 1; day <= 7; day++)
        if (day <= 5 ||
            _weekendOpen ||
            placed[day]!.isNotEmpty ||
            day == todayDay)
          day,
    ];
    final weekendEmpty = placed[6]!.isEmpty && placed[7]!.isEmpty;
    final scaler = MediaQuery.textScalerOf(context);
    final rowHeight = (scaler.scale(58)).clamp(58.0, 92.0);
    const gutter = 34.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: palette.line, width: .6),
          ),
          padding: const EdgeInsets.fromLTRB(2, 6, 4, 8),
          child: Column(
            children: [
              Row(
                children: [
                  const SizedBox(width: gutter),
                  for (final day in days)
                    Expanded(
                      child: _Header(
                        day: day,
                        date: monday.addDays(day - 1),
                        today: day == todayDay,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: rowHeight * slots.length,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: gutter,
                      child: Column(
                        children: [
                          for (final slot in slots)
                            SizedBox(
                              height: rowHeight,
                              child: _SlotCaption(slot: slot),
                            ),
                        ],
                      ),
                    ),
                    for (final day in days)
                      Expanded(
                        child: _DayColumn(
                          day: day,
                          slots: slots,
                          rowHeight: rowHeight,
                          blocks: placed[day]!,
                          today: day == todayDay,
                          onEmptyCell: onEmptyCell,
                          cardBuilder: cardBuilder,
                          groupCardBuilder: widget.groupCardBuilder,
                        ),
                      ),
                  ],
                ),
              ),
              if (weekendEmpty && (days.length < 7 || _weekendOpen))
                InkWell(
                  key: const Key('week-weekend-toggle'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _weekendOpen = !_weekendOpen),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedRotation(
                          turns: _weekendOpen ? .5 : 0,
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                          child: Icon(
                            Icons.expand_more_rounded,
                            size: 16,
                            color: palette.muted,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _weekendOpen ? '收起周末' : '周末没有课 · 展开可添加',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (unplaced.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('不在节次里的课', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final item in unplaced)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: cardBuilder(item, 'extra-${item.originId}'),
            ),
        ],
      ],
    );
  }
}

const _maxLanes = 3;

class _Block {
  _Block(this.items, this.first, this.last);
  final List<ResolvedOccurrence> items;
  final int first;
  int last;
  int lane = 0, lanes = 1;
}

void _assignLanes(List<_Block> blocks) {
  var cluster = <_Block>[];
  var clusterEnd = -1;
  void flush() {
    final ends = <int>[];
    for (final b in cluster) {
      var i = ends.indexWhere((e) => e < b.first);
      if (i < 0) {
        ends.add(b.last);
        i = ends.length - 1;
      } else {
        ends[i] = b.last;
      }
      b.lane = i;
    }
    for (final b in cluster) {
      b.lanes = ends.length;
    }
    cluster = [];
  }

  for (final b in [...blocks]..sort((a, c) => a.first.compareTo(c.first))) {
    if (cluster.isNotEmpty && b.first > clusterEnd) flush();
    cluster.add(b);
    clusterEnd = math.max(clusterEnd, b.last);
  }
  if (cluster.isNotEmpty) flush();
}

/// First and last slot index an occurrence covers, or null when it does not
/// start inside any period (free-time classes are listed below the grid).
(int, int)? _span(ResolvedOccurrence item, List<PeriodSlot> slots) {
  var first = -1;
  for (var i = 0; i < slots.length; i++) {
    if (item.startMinute >= slots[i].startMinute &&
        item.startMinute < slots[i].endMinute) {
      first = i;
      break;
    }
  }
  if (first < 0) return null;
  var last = first;
  for (var i = first + 1; i < slots.length; i++) {
    if (slots[i].startMinute < item.endMinute) last = i;
  }
  return (first, last);
}

class _Header extends StatelessWidget {
  const _Header({required this.day, required this.date, required this.today});
  final int day;
  final CalendarDate date;
  final bool today;
  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    return Semantics(
      key: Key(today ? 'p2-today-header-$day' : 'p2-header-$day'),
      excludeSemantics: true,
      label: '${today ? '今天，' : ''}${p2Weekdays[day - 1]}，${date.iso}',
      child: Container(
        key: Key('p2-day-$day'),
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              p2Weekdays[day - 1].substring(1),
              maxLines: 1,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: today ? palette.navSelected : palette.muted,
              ),
            ),
            const SizedBox(height: 2),
            Container(
              key: today ? Key('p2-today-date-$day') : null,
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: today ? palette.navSelected : Colors.transparent,
                shape: BoxShape.circle,
              ),
              child: Text(
                '${date.day}',
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: today
                      ? Theme.of(context).colorScheme.onPrimary
                      : palette.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SlotCaption extends StatelessWidget {
  const _SlotCaption({required this.slot});
  final PeriodSlot slot;
  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final label = displayPeriodLabel(slot.label);
    final number = RegExp(r'\d+').firstMatch(label)?.group(0);
    return Semantics(
      label:
          '$label ${formatClock(slot.startMinute)} 至 ${formatClock(slot.endMinute)}',
      excludeSemantics: true,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            number ?? (label.isEmpty ? '' : label.characters.first),
            maxLines: 1,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: palette.ink,
            ),
          ),
          Text(
            formatClock(slot.startMinute),
            maxLines: 1,
            style: TextStyle(
              fontSize: 9,
              color: palette.muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.day,
    required this.slots,
    required this.rowHeight,
    required this.blocks,
    required this.today,
    required this.onEmptyCell,
    required this.cardBuilder,
    this.groupCardBuilder,
  });
  final Widget Function(List<ResolvedOccurrence> group, String tag)?
  groupCardBuilder;
  final int day;
  final List<PeriodSlot> slots;
  final double rowHeight;
  final List<_Block> blocks;
  final bool today;
  final void Function(int weekday, String slotId) onEmptyCell;
  final Widget Function(ResolvedOccurrence occurrence, String tag) cardBuilder;

  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final covered = <int>{
      for (final b in blocks)
        for (var i = b.first; i <= b.last; i++) i,
    };
    return LayoutBuilder(
      builder: (context, c) => Stack(
        children: [
          if (today)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  key: Key('p2-today-column-$day'),
                  decoration: BoxDecoration(
                    color: palette.navSelected.withValues(
                      alpha: dark ? .10 : .06,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          for (var i = 0; i < slots.length; i++)
            if (!covered.contains(i))
              Positioned(
                top: i * rowHeight,
                height: rowHeight,
                left: 0,
                right: 0,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Semantics(
                    button: true,
                    label:
                        '${p2Weekdays[day - 1]} ${displayPeriodLabel(slots[i].label)} 空闲，点按添加课程',
                    child: InkWell(
                      key: Key('p2-empty-$day-${slots[i].id}'),
                      borderRadius: BorderRadius.circular(9),
                      onTap: () => onEmptyCell(day, slots[i].id),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: palette.inset.withValues(
                            alpha: dark ? .45 : .55,
                          ),
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          for (final b in blocks)
            Positioned(
              top: b.first * rowHeight,
              height: (b.last - b.first + 1) * rowHeight,
              left: c.maxWidth / b.lanes * b.lane,
              width: c.maxWidth / b.lanes,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: b.items.length > 1 && groupCardBuilder != null
                    ? groupCardBuilder!(
                        b.items,
                        'grid-${b.items.first.originId}',
                      )
                    : cardBuilder(
                        b.items.first,
                        'grid-${b.items.first.originId}',
                      ),
              ),
            ),
        ],
      ),
    );
  }
}
