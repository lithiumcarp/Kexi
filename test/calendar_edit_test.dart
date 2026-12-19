import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/schedule_editing.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';

ScheduleSnapshot calendarSample({bool change = false, bool makeup = false}) =>
    ScheduleSnapshot(
      revision: 7,
      term: TeachingTerm(
        id: 't',
        firstMonday: CalendarDate(2026, 9, 28),
        totalWeeks: 20,
      ),
      periods: [
        PeriodSlot(
          id: 's',
          label: '第 1 节',
          startMinute: 480,
          endMinute: 525,
          order: 0,
        ),
      ],
      courses: [Course(id: 'c', fullName: '合成课程')],
      rules: [
        MeetingRule(
          id: 'r',
          courseId: 'c',
          weekday: 1,
          slotId: 's',
          weeks: WeekPattern.range(1, 20),
        ),
      ],
      changes: change
          ? [
              OccurrenceChange.cancel(
                ruleId: 'r',
                originalDate: CalendarDate(2026, 9, 28),
                revision: 1,
              ),
            ]
          : [],
      additions: makeup
          ? [
              AddedOccurrence(
                id: 'a',
                courseId: 'c',
                actualDate: CalendarDate(2026, 9, 21),
                startMinute: 480,
                endMinute: 525,
              ),
            ]
          : [],
    );

void main() {
  test(
    'calendar shifts weekly dates while keeping IDs, revision and week ranges',
    () {
      final old = calendarSample();
      final next = ScheduleEditing.updateCalendar(
        old,
        firstMonday: CalendarDate(2026, 9, 21),
        totalWeeks: 24,
      );
      expect(next.revision, 7);
      expect(next.term!.id, 't');
      expect(next.rules.single, same(old.rules.single));
      expect(
        OccurrenceResolver(next).forDate(CalendarDate(2026, 9, 21)),
        hasLength(1),
      );
      expect(old.term!.firstMonday, CalendarDate(2026, 9, 28));
    },
  );
  test(
    'explicit cancellation date stays fixed when its origin remains valid',
    () {
      final old = calendarSample(change: true);
      final next = ScheduleEditing.updateCalendar(
        old,
        firstMonday: CalendarDate(2026, 9, 21),
        totalWeeks: 20,
      );
      expect(next.changes.single, same(old.changes.single));
      expect(
        OccurrenceResolver(next).forDate(CalendarDate(2026, 9, 28)),
        isEmpty,
      );
    },
  );
  test(
    'invalid original or new makeup collision rejects without dropping data',
    () {
      expect(
        () => ScheduleEditing.updateCalendar(
          calendarSample(change: true),
          firstMonday: CalendarDate(2026, 10, 5),
          totalWeeks: 20,
        ),
        throwsStateError,
      );
      final old = calendarSample(makeup: true);
      expect(
        () => ScheduleEditing.updateCalendar(
          old,
          firstMonday: CalendarDate(2026, 9, 21),
          totalWeeks: 20,
        ),
        throwsA(isA<ScheduleConflictException>()),
      );
      expect(old.additions.single.actualDate, CalendarDate(2026, 9, 21));
      expect(
        () => ScheduleEditing.updateCalendar(
          old,
          firstMonday: CalendarDate(2026, 9, 22),
          totalWeeks: 20,
        ),
        throwsArgumentError,
      );
    },
  );
}
