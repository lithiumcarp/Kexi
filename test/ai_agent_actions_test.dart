import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_schedule_actions.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';

ScheduleSnapshot agentSample({int revision = 0}) => ScheduleSnapshot(
  revision: revision,
  term: TeachingTerm(
    id: 'term',
    firstMonday: CalendarDate(2026, 9, 28),
    totalWeeks: 20,
  ),
  periods: [
    PeriodSlot(
      id: 'p1',
      label: '第1节',
      startMinute: 480,
      endMinute: 525,
      order: 0,
    ),
    PeriodSlot(
      id: 'p2',
      label: '第2节',
      startMinute: 540,
      endMinute: 585,
      order: 1,
    ),
  ],
  courses: [
    Course(
      id: 'c1',
      fullName: '高数',
      teacher: '张老师',
      room: 'A101',
      colorValue: 0xffcceeff,
    ),
  ],
  rules: [
    MeetingRule(
      id: 'r1',
      courseId: 'c1',
      weekday: 1,
      slotId: 'p1',
      weeks: WeekPattern.range(1, 20),
    ),
  ],
);

void main() {
  test('preview is nonmutating and preserves unspecified course fields', () {
    final original = agentSample();
    final result = AiScheduleActions.preview(original, [
      {'type': 'update_course', 'course_id': 'c1', 'room': 'A502'},
    ], 'op');
    expect(original.courses.single.room, 'A101');
    expect(result.snapshot.courses.single.room, 'A502');
    expect(result.snapshot.courses.single.teacher, '张老师');
    expect(result.snapshot.courses.single.colorValue, 0xffcceeff);
    expect(result.items.single.before, contains('A101'));
    expect(result.items.single.after, contains('A502'));
  });
  test('single reschedule preserves origin and every other teaching week', () {
    final result = AiScheduleActions.preview(agentSample(), [
      {
        'type': 'reschedule_occurrence',
        'origin': 'r1@2026-09-28',
        'date': '2026-10-02',
        'slot_id': 'p2',
      },
    ], 'op');
    final rows = OccurrenceResolver(result.snapshot).allOccurrences();
    expect(
      rows.where((r) => r.originId == 'r1@2026-09-28').single.actualDate.iso,
      '2026-10-02',
    );
    expect(
      rows.where((r) => r.originId == 'r1@2026-09-28').single.startMinute,
      540,
    );
    expect(
      rows.where((r) => r.originId == 'r1@2026-10-05').single.startMinute,
      480,
    );
    expect(rows.length, 20);
  });
  test('future arrangement splits weeks without changing past lessons', () {
    final r = AiScheduleActions.preview(agentSample(), [
      {
        'type': 'update_meeting',
        'rule_id': 'r1',
        'weekday': 2,
        'slot_id': 'p2',
        'from_week': 8,
      },
    ], 'op');
    final rows = OccurrenceResolver(r.snapshot).allOccurrences();
    expect(
      rows.where((r) => r.actualDate.iso == '2026-11-09').single.startMinute,
      480,
    );
    expect(rows.any((r) => r.actualDate.iso == '2026-11-16'), isFalse);
    expect(
      rows.where((r) => r.actualDate.iso == '2026-11-17').single.startMinute,
      540,
    );
    expect(rows.length, 20);
    expect(r.requiresConfirmation, isTrue);
  });
  test('atomic batch may reuse new course while deterministic IDs prevent duplicates', () {
    final ops = <Map<String, dynamic>>[
      {
        'type': 'add_meeting',
        'course_name': '英语',
        'weekday': 2,
        'slot_id': 'p1',
        'weeks': [1, 2],
      },
      {
        'type': 'add_meeting',
        'course_name': '英语',
        'weekday': 4,
        'slot_id': 'p2',
        'weeks': [1, 2],
      },
    ];
    final a = AiScheduleActions.preview(agentSample(), ops, 'fixed');
    final b = AiScheduleActions.preview(agentSample(), ops, 'fixed');
    expect(a.snapshot.courses.length, 2);
    expect(a.snapshot.rules.length, 3);
    expect(a.snapshot.rules.last.id, b.snapshot.rules.last.id);
  });
  test('conflicting batch leaves source intact', () {
    final source = agentSample();
    expect(
      () => AiScheduleActions.preview(source, [
        {
          'type': 'add_meeting',
          'course_name': '英语',
          'weekday': 1,
          'slot_id': 'p1',
          'weeks': [1],
        },
      ], 'op'),
      throwsA(isA<Exception>()),
    );
    expect(source.courses.length, 1);
    expect(source.rules.length, 1);
  });
  for (final op in <Map<String, dynamic>>[
    {
      'type': 'update_course',
      'course_id': 'c1',
      'room': 'A502',
      'sql': 'DELETE',
    },
    {
      'type': 'add_meeting',
      'course_id': 'c1',
      'weekday': 8,
      'slot_id': 'p1',
      'weeks': [1],
    },
    {
      'type': 'add_meeting',
      'course_id': 'c1',
      'weekday': 2,
      'slot_id': 'p1',
      'weeks': [21],
    },
    {'type': 'cancel_occurrence', 'origin': 'r1@2026-09-29'},
    {'type': 'update_course', 'course_id': 'fake', 'room': 'A502'},
    {
      'type': 'add_makeup',
      'course_id': 'c1',
      'date': '2026-02-30',
      'start': '08:00',
      'end': '09:00',
    },
  ]) {
    test(
      'rejects invalid or unauthorized arguments: $op',
      () => expect(
        () => AiScheduleActions.preview(agentSample(), [op], 'op'),
        throwsA(anything),
      ),
    );
  }
  test('cancel and makeup affect exactly one occurrence', () {
    final r = AiScheduleActions.preview(agentSample(), [
      {'type': 'cancel_occurrence', 'origin': 'r1@2026-09-28'},
      {
        'type': 'add_makeup',
        'course_id': 'c1',
        'date': '2026-10-03',
        'start': '09:00',
        'end': '09:45',
      },
    ], 'op');
    final rows = OccurrenceResolver(r.snapshot).allOccurrences();
    expect(rows.any((r) => r.actualDate.iso == '2026-09-28'), isFalse);
    expect(
      rows.where((r) => r.actualDate.iso == '2026-10-03').single.room,
      'A101',
    );
    expect(rows.length, 20);
  });
}
