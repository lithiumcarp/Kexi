import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/schedule_editing.dart';

void main() {
  ScheduleSnapshot sample({bool meetings = true}) => ScheduleSnapshot(
    term: TeachingTerm(
      id: 't',
      firstMonday: CalendarDate(2026, 9, 28),
      totalWeeks: 20,
    ),
    revision: 5,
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
    rules: meetings
        ? [
            MeetingRule(
              id: 'r',
              courseId: 'c',
              weekday: 1,
              slotId: 's',
              weeks: WeekPattern.range(1, 20),
            ),
          ]
        : [],
  );

  test('term lengthening preserves IDs, date, rule ranges and revision', () {
    final old = sample();
    final next = ScheduleEditing.updateTermWeeks(old, 24);
    expect(next.term!.totalWeeks, 24);
    expect(next.term!.id, 't');
    expect(next.term!.firstMonday, old.term!.firstMonday);
    expect(next.rules.single.weeks.endWeek, 20);
    expect(next.periods.single, same(old.periods.single));
    expect(next.revision, 5);
    next.validate();
  });
  test('shortening is allowed when no arrangement lies beyond it', () {
    expect(
      ScheduleEditing.updateTermWeeks(
        sample(meetings: false),
        16,
      ).term!.totalWeeks,
      16,
    );
  });
  test('invalid and destructive shortening fails without changing source', () {
    final old = sample();
    expect(
      () => ScheduleEditing.updateTermWeeks(old, 16),
      throwsA(isA<StateError>()),
    );
    expect(() => ScheduleEditing.updateTermWeeks(old, 0), throwsArgumentError);
    expect(() => ScheduleEditing.updateTermWeeks(old, 61), throwsArgumentError);
    expect(old.term!.totalWeeks, 20);
    expect(old.rules.single.weeks.endWeek, 20);
  });
}
