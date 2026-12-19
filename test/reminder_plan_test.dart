import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/reminder_plan.dart';
import 'package:ruqiclass_p0/local_preferences.dart';

ScheduleSnapshot fixture() => ScheduleSnapshot(
  revision: 7,
  courses: [Course(id: 'c', fullName: '演示课', room: '测试教室')],
  additions: [
    AddedOccurrence(
      id: 'a',
      courseId: 'c',
      actualDate: CalendarDate(2026, 10, 4),
      startMinute: 600,
      endMinute: 650,
    ),
    AddedOccurrence(
      id: 'b',
      courseId: 'c',
      actualDate: CalendarDate(2026, 10, 4),
      startMinute: 650,
      endMinute: 652,
    ),
  ],
);
void main() {
  test('live plan uses resolved identities and local course times', () {
    final plan = ReminderPlan.fromSchedule(
      fixture(),
      const LocalPreferences(remindersEnabled: true),
      timetableId: 'school',
    ).toJson();
    final lessons = plan['liveCourses'] as List;
    expect(plan['liveEnabled'], true);
    expect(lessons, hasLength(2));
    expect(lessons.first['originId'], 'school/a');
    expect(lessons.first['startLocal'], '2026-10-04T10:00:00');
    expect(lessons.first['endLocal'], '2026-10-04T10:50:00');
    expect(lessons.first['title'], '演示课');
    expect(lessons.first['room'], '测试教室');
  });
  test('live preference round trips without changing master opt-in', () {
    final legacy = const LocalPreferences().toJson()..remove('liveActivities');
    final old = LocalPreferences.fromJson(legacy);
    expect(old.remindersEnabled, false);
    expect(old.liveActivities, true);
    final changed = old.copyWith(liveActivities: false);
    expect(LocalPreferences.fromJson(changed.toJson()).liveActivities, false);
    expect(
      ReminderPlan.fromSchedule(fixture(), changed).toJson()['liveEnabled'],
      false,
    );
  });
  test(
    'legacy plan serializes default timetable without changing event IDs',
    () {
      final plan = ReminderPlan.fromSchedule(
        fixture(),
        const LocalPreferences(),
      );
      expect(plan.toJson()['timetableId'], 'default');
      expect(plan.events.first.id, 'a::before');
      expect(plan.events.first.originId, 'a');
    },
  );
  test(
    'copied courses in different timetables have independent event tokens',
    () {
      final first = ReminderPlan.fromSchedule(
        fixture(),
        const LocalPreferences(),
        timetableId: 'timetable-a',
      );
      final second = ReminderPlan.fromSchedule(
        fixture(),
        const LocalPreferences(),
        timetableId: 'timetable-b',
      );
      expect(first.toJson()['timetableId'], 'timetable-a');
      expect(first.events.first.originId, 'timetable-a/a');
      expect(first.events.first.id, 'timetable-a/a::before');
      expect(first.events.map((e) => e.id), [
        'timetable-a/a::before',
        'timetable-a/a::ending',
        'timetable-a/a::after',
        'timetable-a/b::before',
        'timetable-a/b::ending',
      ]);
      expect(
        '${first.events.first.id}|${first.events.first.toJson()['fireLocal']}',
        'timetable-a/a::before|2026-10-04T09:45:00',
      );
      expect(
        first.events
            .map((e) => e.id)
            .toSet()
            .intersection(second.events.map((e) => e.id).toSet()),
        isEmpty,
      );
    },
  );
  test('cancellation and moves outside the term follow resolver output', () {
    final original = CalendarDate(2026, 10, 5);
    final schedule = ScheduleSnapshot(
      term: TeachingTerm(id: 't', firstMonday: original, totalWeeks: 1),
      periods: [
        PeriodSlot(
          id: 'p',
          label: '1',
          startMinute: 600,
          endMinute: 650,
          order: 0,
        ),
      ],
      courses: fixture().courses,
      rules: [
        for (final id in ['move', 'cancel'])
          MeetingRule(
            id: id,
            courseId: 'c',
            weekday: 1,
            slotId: 'p',
            weeks: WeekPattern.range(1, 1),
          ),
      ],
      changes: [
        OccurrenceChange.cancel(
          ruleId: 'cancel',
          originalDate: original,
          revision: 1,
        ),
        OccurrenceChange.replace(
          ruleId: 'move',
          originalDate: original,
          revision: 1,
          actualDate: CalendarDate(2026, 10, 20),
          startMinute: 900,
          endMinute: 950,
          roomOverride: '新教室',
        ),
      ],
    );
    final events = ReminderPlan.fromSchedule(
      schedule,
      const LocalPreferences(),
    ).events;
    expect(events, hasLength(2));
    expect(events.every((e) => e.originId == 'move@2026-10-05'), true);
    expect(events.first.toJson()['fireLocal'], '2026-10-20T14:45:00');
    expect(events.first.body, contains('新教室'));
    final named = ReminderPlan.fromSchedule(
      schedule,
      const LocalPreferences(),
      timetableId: 'school',
    );
    expect(named.events.map((e) => e.originId), [
      'school/move@2026-10-05',
      'school/move@2026-10-05',
    ]);
  });
  test('reminder default is off and old preferences migrate safely', () {
    final json = const LocalPreferences().toJson();
    for (final key in [
      'remindersEnabled',
      'remindBefore',
      'remindEnding',
      'remindAfter',
      'reminderPrompted',
    ]) {
      json.remove(key);
    }
    final restored = LocalPreferences.fromJson(json);
    expect(restored.remindersEnabled, false);
    expect(
      restored.remindBefore && restored.remindEnding && restored.remindAfter,
      true,
    );
    expect(restored.reminderPrompted, false);
  });
  test('raw events retain adjacent same-name identities and deadlines', () {
    final plan = ReminderPlan.fromSchedule(
      fixture(),
      const LocalPreferences(remindersEnabled: true),
    );
    expect(plan.revision, 7);
    expect(plan.events, hasLength(5));
    final first = plan.events.singleWhere((e) => e.id == 'a::before');
    expect(first.toJson()['fireLocal'], '2026-10-04T09:45:00');
    expect(first.toJson()['expiresLocal'], '2026-10-04T10:10:00');
    final ending = plan.events.singleWhere((e) => e.id == 'b::ending');
    expect(ending.toJson()['fireLocal'], '2026-10-04T10:50:00');
    final after = plan.events.singleWhere((e) => e.id == 'a::after');
    expect(after.body, contains('10:50'));
    expect(after.toJson()['expiresLocal'], '2026-10-04T10:52:00');
    expect(plan.events.map((e) => e.id).toSet(), hasLength(5));
  });
  test('no post-class event if next course is beyond seven days', () {
    final schedule = ScheduleSnapshot(
      courses: fixture().courses,
      additions: [
        fixture().additions.first,
        AddedOccurrence(
          id: 'late',
          courseId: 'c',
          actualDate: CalendarDate(2026, 10, 12),
          startMinute: 600,
          endMinute: 650,
        ),
      ],
    );
    expect(
      ReminderPlan.fromSchedule(
        schedule,
        const LocalPreferences(),
      ).events.where((e) => e.kind == 'after'),
      isEmpty,
    );
  });
  test('midnight end uses next calendar day without timezone suffix', () {
    final schedule = ScheduleSnapshot(
      courses: fixture().courses,
      additions: [
        AddedOccurrence(
          id: 'night',
          courseId: 'c',
          actualDate: CalendarDate(2026, 10, 4),
          startMinute: 1430,
          endMinute: 1440,
        ),
      ],
    );
    final e = ReminderPlan.fromSchedule(
      schedule,
      const LocalPreferences(),
    ).events.singleWhere((e) => e.kind == 'ending');
    expect(e.toJson()['deadlineLocal'], '2026-10-05T00:00:00');
  });
}
