import '../lib/domain/calendar.dart';
import '../lib/domain/models.dart';

class ResolvedOccurrence {
  const ResolvedOccurrence({
    required this.originId,
    required this.courseId,
    required this.title,
    required this.actualDate,
    required this.startMinute,
    required this.endMinute,
    this.ruleId,
    this.room,
    this.teacher,
    this.colorValue,
  });

  final String originId;
  final String courseId;
  final String title;
  final CalendarDate actualDate;
  final int startMinute;
  final int endMinute;
  final String? ruleId;
  final String? room;
  final String? teacher;
  final int? colorValue;
}

class OccurrenceConflict {
  const OccurrenceConflict(this.first, this.second);
  final ResolvedOccurrence first;
  final ResolvedOccurrence second;
  CalendarDate get actualDate => first.actualDate;
}

class CurrentNext {
  const CurrentNext(this.current, this.next);
  final ResolvedOccurrence? current;
  final ResolvedOccurrence? next;
}

/// The single source of resolved course instances for all future consumers.
class OccurrenceResolver {
  OccurrenceResolver(this.schedule) {
    schedule.validate();
  }

  final ScheduleSnapshot schedule;

  /// Includes moved and added instances outside the original teaching term.
  List<ResolvedOccurrence> allOccurrences() => List.unmodifiable(_all());

  List<ResolvedOccurrence> forDate(CalendarDate date) => between(date, date);

  List<ResolvedOccurrence> forTeachingWeek(int week) {
    final monday = schedule.term?.mondayOfWeek(week);
    if (monday == null) return const [];
    return between(monday, monday.addDays(6));
  }

  List<ResolvedOccurrence> between(CalendarDate first, CalendarDate last) {
    if (last.compareTo(first) < 0) throw ArgumentError('Reversed date range');
    return _all()
        .where(
          (item) =>
              item.actualDate.compareTo(first) >= 0 &&
              item.actualDate.compareTo(last) <= 0,
        )
        .toList();
  }

  List<OccurrenceConflict> findConflicts() {
    return conflictSamples().toList();
  }

  /// Same chronological conflict semantics; callers may stop before allocating
  /// every pair (CSV previews only need bounded, actionable row diagnostics).
  Iterable<OccurrenceConflict> conflictSamples() sync* {
    final all = _all();
    for (var i = 0; i < all.length; i++) {
      for (var j = i + 1; j < all.length; j++) {
        final a = all[i];
        final b = all[j];
        if (a.actualDate != b.actualDate) break;
        if (b.startMinute >= a.endMinute) break;
        if (a.startMinute < b.endMinute && b.startMinute < a.endMinute) {
          yield OccurrenceConflict(a, b);
        }
      }
    }
  }

  CurrentNext at(DateTime now) {
    final today = CalendarDate(now.year, now.month, now.day);
    final minute = now.hour * 60 + now.minute;
    final upcoming = between(today, today.addDays(7));
    ResolvedOccurrence? current;
    ResolvedOccurrence? next;
    for (final item in upcoming) {
      if (item.actualDate == today &&
          item.startMinute <= minute &&
          item.endMinute > minute) {
        current ??= item;
      } else if (item.actualDate.compareTo(today) > 0 ||
          (item.actualDate == today && item.startMinute > minute)) {
        next ??= item;
      }
    }
    return CurrentNext(current, next);
  }

  List<ResolvedOccurrence> _all() {
    final term = schedule.term;
    final courses = {for (final course in schedule.courses) course.id: course};
    final periods = {for (final slot in schedule.periods) slot.id: slot};
    final changes = schedule.effectiveChanges;
    final result = <ResolvedOccurrence>[];

    if (term != null) {
      for (final rule in schedule.rules) {
        final course = courses[rule.courseId]!;
        final slot = periods[rule.slotId]!;
        for (final week in rule.weeks.weeksThrough(term.totalWeeks)) {
          final originalDate = term
              .mondayOfWeek(week)
              .addDays(rule.weekday - 1);
          final originId = '${rule.id}@${originalDate.iso}';
          final change = changes[originId];
          if (change?.kind == ChangeKind.cancel) continue;
          result.add(
            ResolvedOccurrence(
              originId: originId,
              courseId: course.id,
              title: course.fullName,
              actualDate: change?.actualDate ?? originalDate,
              startMinute: change?.startMinute ?? slot.startMinute,
              endMinute: change?.endMinute ?? slot.endMinute,
              ruleId: rule.id,
              room: change?.roomOverride ?? rule.roomOverride ?? course.room,
              teacher:
                  change?.teacherOverride ??
                  rule.teacherOverride ??
                  course.teacher,
              colorValue: course.colorValue,
            ),
          );
        }
      }
    }

    for (final added in schedule.additions) {
      final course = courses[added.courseId]!;
      result.add(
        ResolvedOccurrence(
          originId: added.id,
          courseId: course.id,
          title: course.fullName,
          actualDate: added.actualDate,
          startMinute: added.startMinute,
          endMinute: added.endMinute,
          room: added.roomOverride ?? course.room,
          teacher: added.teacherOverride ?? course.teacher,
          colorValue: course.colorValue,
        ),
      );
    }

    result.sort((a, b) {
      final date = a.actualDate.compareTo(b.actualDate);
      if (date != 0) return date;
      final start = a.startMinute.compareTo(b.startMinute);
      if (start != 0) return start;
      final end = a.endMinute.compareTo(b.endMinute);
      return end != 0 ? end : a.originId.compareTo(b.originId);
    });
    return result;
  }
}
