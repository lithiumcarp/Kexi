import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';
import 'package:ruqiclass_p0/domain/schedule_editing.dart';

final _term = TeachingTerm(
  id: 'term',
  firstMonday: CalendarDate(2026, 9, 21),
  totalWeeks: 20,
);
final _slots = [
  PeriodSlot(id: 'a', label: '1–2', startMinute: 510, endMinute: 600, order: 0),
  PeriodSlot(id: 'b', label: '3–4', startMinute: 615, endMinute: 705, order: 1),
];

void main() {
  test(
    'first setup begins empty and records confirmed absolute slot times',
    () {
      final initial = ScheduleEditing.initialize(term: _term, periods: _slots);
      expect(initial.courses, isEmpty);
      expect(initial.rules, isEmpty);
      expect(initial.periods.first.startMinute, 510);
      expect(initial.term!.firstMonday, CalendarDate(2026, 9, 21));
    },
  );

  test('existing course can gain a second independent meeting', () {
    var schedule = ScheduleEditing.initialize(term: _term, periods: _slots);
    schedule = ScheduleEditing.addMeeting(
      schedule,
      newCourse: Course(id: 'c', fullName: '合成课程', room: '默认地点'),
      rule: MeetingRule(
        id: 'r1',
        courseId: 'c',
        weekday: 1,
        slotId: 'a',
        weeks: WeekPattern.range(1, 20),
      ),
    );
    schedule = ScheduleEditing.addMeeting(
      schedule,
      rule: MeetingRule(
        id: 'r2',
        courseId: 'c',
        weekday: 2,
        slotId: 'b',
        weeks: WeekPattern.odd(1, 19),
        roomOverride: '本安排地点',
      ),
    );
    expect(schedule.courses, hasLength(1));
    expect(schedule.rules, hasLength(2));
    final tuesday = OccurrenceResolver(schedule)
        .forDate(CalendarDate(2026, 9, 22));
    expect(tuesday.single.room, '本安排地点');
    expect(tuesday.single.courseId, 'c');
  });

  test('single change keeps origin and other weeks unchanged', () {
    var schedule = ScheduleEditing.addMeeting(
      ScheduleEditing.initialize(term: _term, periods: _slots),
      newCourse: Course(id: 'c', fullName: '合成课程'),
      rule: MeetingRule(
        id: 'r',
        courseId: 'c',
        weekday: 1,
        slotId: 'a',
        weeks: WeekPattern.range(1, 20),
      ),
    );
    schedule = ScheduleEditing.putChange(
      schedule,
      OccurrenceChange.replace(
        ruleId: 'r',
        originalDate: CalendarDate(2026, 9, 21),
        revision: 1,
        actualDate: CalendarDate(2026, 9, 23),
      ),
    );
    final resolver = OccurrenceResolver(schedule);
    expect(resolver.forDate(CalendarDate(2026, 9, 21)), isEmpty);
    expect(
      resolver.forDate(CalendarDate(2026, 9, 23)).single.originId,
      'r@2026-09-21',
    );
    expect(
      resolver.forDate(CalendarDate(2026, 9, 28)).single.originId,
      'r@2026-09-28',
    );
  });

  test('true overlap is rejected, but separate teaching weeks coexist', () {
    var schedule = ScheduleEditing.addMeeting(
      ScheduleEditing.initialize(term: _term, periods: _slots),
      newCourse: Course(id: 'c1', fullName: 'A'),
      rule: MeetingRule(
        id: 'r1',
        courseId: 'c1',
        weekday: 1,
        slotId: 'a',
        weeks: WeekPattern.custom({3}),
      ),
    );
    schedule = ScheduleEditing.addMeeting(
      schedule,
      newCourse: Course(id: 'c2', fullName: 'B'),
      rule: MeetingRule(
        id: 'r2',
        courseId: 'c2',
        weekday: 1,
        slotId: 'a',
        weeks: WeekPattern.custom({4}),
      ),
    );
    expect(schedule.rules, hasLength(2));
    expect(
      () => ScheduleEditing.addMeeting(
        schedule,
        newCourse: Course(id: 'c3', fullName: 'C'),
        rule: MeetingRule(
          id: 'r3',
          courseId: 'c3',
          weekday: 1,
          slotId: 'a',
          weeks: WeekPattern.custom({3}),
        ),
      ),
      throwsA(isA<ScheduleConflictException>()),
    );
  });

  test(
    'deleting an arrangement removes its exceptions and keeps course reusable',
    () {
      var schedule = ScheduleEditing.addMeeting(
        ScheduleEditing.initialize(term: _term, periods: _slots),
        newCourse: Course(id: 'c', fullName: '合成课程'),
        rule: MeetingRule(
          id: 'r',
          courseId: 'c',
          weekday: 1,
          slotId: 'a',
          weeks: WeekPattern.range(1, 20),
        ),
      );
      schedule = ScheduleEditing.putChange(
        schedule,
        OccurrenceChange.cancel(
          ruleId: 'r',
          originalDate: CalendarDate(2026, 9, 21),
          revision: 1,
        ),
      );
      final deleted = ScheduleEditing.removeMeeting(schedule, 'r');
      expect(deleted.rules, isEmpty);
      expect(deleted.changes, isEmpty);
      expect(deleted.courses.single.id, 'c');
    },
  );

  test('removing a referenced school slot is rejected', () {
    final schedule = ScheduleEditing.addMeeting(
      ScheduleEditing.initialize(term: _term, periods: _slots),
      newCourse: Course(id: 'c', fullName: '合成课程'),
      rule: MeetingRule(
        id: 'r',
        courseId: 'c',
        weekday: 1,
        slotId: 'a',
        weeks: WeekPattern.range(1, 20),
      ),
    );
    expect(
      () => ScheduleEditing.updatePeriods(schedule, [_slots.last]),
      throwsStateError,
    );
  });

  test('a course stays protected while referenced, then can be removed', () {
    final withRule = ScheduleEditing.addMeeting(
      ScheduleEditing.initialize(term: _term, periods: _slots),
      newCourse: Course(id: 'c', fullName: '合成课程'),
      rule: MeetingRule(
        id: 'r',
        courseId: 'c',
        weekday: 1,
        slotId: 'a',
        weeks: WeekPattern.range(1, 20),
      ),
    );
    expect(() => ScheduleEditing.removeCourse(withRule, 'c'), throwsStateError);
    final withoutRule = ScheduleEditing.removeMeeting(withRule, 'r');
    final withoutCourse = ScheduleEditing.removeCourse(withoutRule, 'c');
    expect(withoutCourse.courses, isEmpty);
  });
}
