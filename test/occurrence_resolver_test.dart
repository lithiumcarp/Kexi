import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';

final _term = TeachingTerm(
  id: 'fixture-term',
  firstMonday: CalendarDate(2026, 9, 21),
  totalWeeks: 20,
);
final _slots = [
  PeriodSlot(
    id: '1-2',
    label: '1–2',
    startMinute: 510,
    endMinute: 600,
    order: 0,
  ),
  PeriodSlot(
    id: '3-4',
    label: '3–4',
    startMinute: 615,
    endMinute: 705,
    order: 1,
  ),
  PeriodSlot(
    id: '5-6',
    label: '5–6',
    startMinute: 715,
    endMinute: 755,
    order: 2,
  ),
];

ScheduleSnapshot _fixtureSchedule() => ScheduleSnapshot(
  term: _term,
  periods: _slots,
  courses: [
    Course(id: 'math', fullName: '经济数学 1'),
    Course(id: 'economics', fullName: '微观经济学'),
    Course(id: 'ethics', fullName: '思想道德与法治'),
    Course(id: 'ai', fullName: '人工智能素养', colorValue: 0xFFBBDDEE),
    Course(id: 'labor', fullName: '劳动教育 1'),
  ],
  rules: [
    MeetingRule(
      id: 'math-r',
      courseId: 'math',
      weekday: 1,
      slotId: '1-2',
      weeks: WeekPattern.range(4, 11),
    ),
    MeetingRule(
      id: 'econ-r',
      courseId: 'economics',
      weekday: 1,
      slotId: '1-2',
      weeks: WeekPattern.range(12, 19),
    ),
    MeetingRule(
      id: 'ethics-a',
      courseId: 'ethics',
      weekday: 2,
      slotId: '3-4',
      weeks: WeekPattern.range(1, 20),
    ),
    MeetingRule(
      id: 'ethics-b',
      courseId: 'ethics',
      weekday: 2,
      slotId: '5-6',
      weeks: WeekPattern.range(1, 20),
    ),
    MeetingRule(
      id: 'ai-even',
      courseId: 'ai',
      weekday: 5,
      slotId: '3-4',
      weeks: WeekPattern.even(4, 18),
      roomOverride: '7号楼 A605',
    ),
    MeetingRule(
      id: 'ai-odd',
      courseId: 'ai',
      weekday: 5,
      slotId: '3-4',
      weeks: WeekPattern.odd(5, 19),
      roomOverride: 'T115 机房',
      teacherOverride: '吴观全',
    ),
    MeetingRule(
      id: 'labor-a',
      courseId: 'labor',
      weekday: 3,
      slotId: '1-2',
      weeks: WeekPattern.range(7, 8),
      roomOverride: '7号楼 C202',
    ),
    MeetingRule(
      id: 'labor-b',
      courseId: 'labor',
      weekday: 3,
      slotId: '1-2',
      weeks: WeekPattern.range(9, 14),
      roomOverride: '校内各区域',
    ),
  ],
);

void main() {
  test('baseline week 10/12 courses do not coexist in one slot', () {
    final resolver = OccurrenceResolver(_fixtureSchedule());
    final week10 = resolver.forTeachingWeek(10);
    final week12 = resolver.forTeachingWeek(12);
    expect(
      week10
          .where(
            (item) => item.actualDate.weekday == 1 && item.startMinute == 510,
          )
          .map((item) => item.title),
      ['经济数学 1'],
    );
    expect(
      week12
          .where(
            (item) => item.actualDate.weekday == 1 && item.startMinute == 510,
          )
          .map((item) => item.title),
      ['微观经济学'],
    );
    expect(resolver.findConflicts(), isEmpty);
  });

  test('adjacent same-name Tuesday meetings retain separate identities', () {
    final tuesday = OccurrenceResolver(_fixtureSchedule())
        .forDate(CalendarDate(2026, 11, 24))
        .where((item) => item.courseId == 'ethics')
        .toList();
    expect(tuesday, hasLength(2));
    expect(tuesday.map((item) => item.originId).toSet(), hasLength(2));
    expect(tuesday.map((item) => item.startMinute), [615, 715]);
  });

  test(
    'odd/even AI rooms and teacher are rule-specific but color is stable',
    () {
      final resolver = OccurrenceResolver(_fixtureSchedule());
      final even = resolver
          .forTeachingWeek(10)
          .singleWhere((item) => item.courseId == 'ai');
      final odd = resolver
          .forTeachingWeek(11)
          .singleWhere((item) => item.courseId == 'ai');
      expect(even.room, '7号楼 A605');
      expect(even.teacher, isNull);
      expect(odd.room, 'T115 机房');
      expect(odd.teacher, '吴观全');
      expect(even.colorValue, odd.colorValue);
    },
  );

  test('labor location changes by teaching week without a false overlap', () {
    final resolver = OccurrenceResolver(_fixtureSchedule());
    expect(
      resolver
          .forTeachingWeek(8)
          .singleWhere((item) => item.courseId == 'labor')
          .room,
      '7号楼 C202',
    );
    expect(
      resolver
          .forTeachingWeek(12)
          .singleWhere((item) => item.courseId == 'labor')
          .room,
      '校内各区域',
    );
  });

  test('move across date keeps origin and appears exactly once at target', () {
    final source = CalendarDate(2026, 10, 5);
    final target = CalendarDate(2026, 10, 7);
    final schedule = ScheduleSnapshot(
      term: _term,
      periods: _slots,
      courses: [Course(id: 'c', fullName: '合成课程')],
      rules: [
        MeetingRule(
          id: 'R1',
          courseId: 'c',
          weekday: 1,
          slotId: '1-2',
          weeks: WeekPattern.range(1, 20),
        ),
      ],
      changes: [
        OccurrenceChange.replace(
          ruleId: 'R1',
          originalDate: source,
          revision: 1,
          actualDate: target,
          startMinute: 870,
          endMinute: 960,
        ),
      ],
    );
    final resolver = OccurrenceResolver(schedule);
    expect(resolver.forDate(source), isEmpty);
    final moved = resolver.forDate(target).single;
    expect(moved.originId, 'R1@2026-10-05');
    expect((moved.startMinute, moved.endMinute), (870, 960));
  });

  test('latest change wins regardless of list order; cancel and add remain separate', () {
    final source = CalendarDate(2026, 10, 5);
    final oldMove = OccurrenceChange.replace(
      ruleId: 'R1',
      originalDate: source,
      revision: 1,
      actualDate: CalendarDate(2026, 10, 7),
    );
    final latestMove = OccurrenceChange.replace(
      ruleId: 'R1',
      originalDate: source,
      revision: 2,
      actualDate: CalendarDate(2026, 10, 8),
    );
    final schedule = ScheduleSnapshot(
      term: _term,
      periods: _slots,
      courses: [Course(id: 'c', fullName: '合成课程')],
      rules: [
        MeetingRule(
          id: 'R1',
          courseId: 'c',
          weekday: 1,
          slotId: '1-2',
          weeks: WeekPattern.range(1, 20),
        ),
      ],
      changes: [latestMove, oldMove],
      additions: [
        AddedOccurrence(
          id: 'ADD-1',
          courseId: 'c',
          actualDate: CalendarDate(2026, 10, 7),
          startMinute: 870,
          endMinute: 960,
        ),
      ],
    );
    final resolver = OccurrenceResolver(schedule);
    expect(resolver.forDate(source), isEmpty);
    expect(
      resolver.forDate(CalendarDate(2026, 10, 8)).single.originId,
      'R1@2026-10-05',
    );
    expect(
      resolver.forDate(CalendarDate(2026, 10, 7)).single.originId,
      'ADD-1',
    );

    final cancelled = OccurrenceResolver(
      ScheduleSnapshot(
        term: _term,
        periods: _slots,
        courses: schedule.courses,
        rules: schedule.rules,
        changes: [
          OccurrenceChange.cancel(
            ruleId: 'R1',
            originalDate: source,
            revision: 3,
          ),
        ],
      ),
    );
    expect(cancelled.forDate(source), isEmpty);
  });

  test(
    'cross-week move is found in destination week and true overlap is reported',
    () {
      final source = CalendarDate(2026, 10, 5);
      final target = CalendarDate(2026, 10, 12);
      final schedule = ScheduleSnapshot(
        term: _term,
        periods: _slots,
        courses: [
          Course(id: 'a', fullName: 'A'),
          Course(id: 'b', fullName: 'B'),
        ],
        rules: [
          MeetingRule(
            id: 'R2',
            courseId: 'a',
            weekday: 1,
            slotId: '1-2',
            weeks: WeekPattern.custom({3}),
          ),
          MeetingRule(
            id: 'R3',
            courseId: 'b',
            weekday: 1,
            slotId: '1-2',
            weeks: WeekPattern.custom({4}),
          ),
        ],
        changes: [
          OccurrenceChange.replace(
            ruleId: 'R2',
            originalDate: source,
            revision: 1,
            actualDate: target,
          ),
        ],
      );
      final resolver = OccurrenceResolver(schedule);
      expect(resolver.forTeachingWeek(3), isEmpty);
      expect(
        resolver.forTeachingWeek(4).map((item) => item.originId),
        contains('R2@2026-10-05'),
      );
      final conflicts = resolver.findConflicts();
      expect(conflicts, hasLength(1));
      expect(conflicts.single.actualDate, target);
    },
  );

  test('current/next derive from the same resolved occurrences', () {
    final resolver = OccurrenceResolver(_fixtureSchedule());
    final state = resolver.at(DateTime(2026, 11, 23, 9));
    expect(state.current?.title, '经济数学 1');
    expect(state.next?.actualDate, CalendarDate(2026, 11, 24));
    expect(state.next?.title, '思想道德与法治');
  });
}
