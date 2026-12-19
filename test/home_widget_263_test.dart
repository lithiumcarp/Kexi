import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/home_widgets/home_widget_plan.dart';

ScheduleSnapshot sample({List<OccurrenceChange> changes = const []}) =>
    ScheduleSnapshot(
      revision: 7,
      term: TeachingTerm(
        id: 'term',
        firstMonday: CalendarDate(2026, 10, 19),
        totalWeeks: 2,
      ),
      periods: [
        PeriodSlot(
          id: 'p',
          label: '第一节',
          startMinute: 480,
          endMinute: 530,
          order: 0,
        ),
      ],
      courses: [Course(id: 'c', fullName: '高等数学', room: '教学楼 301')],
      rules: [
        MeetingRule(
          id: 'r',
          courseId: 'c',
          weekday: 1,
          slotId: 'p',
          weeks: WeekPattern.range(1, 2),
        ),
      ],
      changes: changes,
      additions: [
        AddedOccurrence(
          id: 'extra',
          courseId: 'c',
          actualDate: CalendarDate(2026, 10, 20),
          startMinute: 540,
          endMinute: 590,
        ),
      ],
    );

void main() {
  test('cache becomes invalid if clock rolls back before resolved window', () {
    final table = HomeWidgetTable.resolve(
      id: 't',
      name: '课表',
      schedule: sample(),
      now: DateTime(2026, 10, 19, 9),
    );
    expect(table.validAt(DateTime(2026, 10, 19, 8)), isFalse);
    expect(table.validAt(DateTime(2026, 10, 19, 10)), isTrue);
    expect(table.validAt(table.validUntil), isFalse);
  });
  test(
    'uses resolver for cancellation, cross-day move and independent makeup',
    () {
      final table = HomeWidgetTable.resolve(
        id: 't',
        name: '课表',
        schedule: sample(
          changes: [
            OccurrenceChange.cancel(
              ruleId: 'r',
              originalDate: CalendarDate(2026, 10, 19),
              revision: 1,
            ),
            OccurrenceChange.replace(
              ruleId: 'r',
              originalDate: CalendarDate(2026, 10, 26),
              revision: 2,
              actualDate: CalendarDate(2026, 10, 21),
              roomOverride: '实验楼',
            ),
          ],
        ),
        now: DateTime(2026, 10, 19),
      );
      expect(table.courses.map((c) => c.originId), ['extra', 'r@2026-10-26']);
      expect(table.courses.last.room, '实验楼');
      expect(table.courses.last.start, DateTime(2026, 10, 21, 8));
    },
  );
  test(
    'current boundary excludes ended class, next within 7 days is shown',
    () {
      final table = HomeWidgetTable.resolve(
        id: 't',
        name: '课表',
        schedule: sample(),
        now: DateTime(2026, 10, 19),
      );
      expect(table.at(DateTime(2026, 10, 19, 8)).current?.courseId, 'c');
      expect(table.at(DateTime(2026, 10, 19, 8, 50)).current, isNull);
      expect(table.at(DateTime(2026, 10, 19, 8, 50)).next?.originId, 'extra');
      expect(table.at(DateTime(2026, 10, 21)).next?.originId, 'r@2026-10-26');
    },
  );
  test('7 days inclusive and midnight preserve local calendar', () {
    final table = HomeWidgetTable.resolve(
      id: 't',
      name: '课表',
      schedule: sample(),
      now: DateTime(2026, 10, 12),
    );
    expect(table.at(DateTime(2026, 10, 12, 8)).next?.originId, 'r@2026-10-19');
    expect(table.at(DateTime(2026, 10, 12, 7, 59)).next, isNull);
  });
  test(
    'cache is bounded and truncated horizon never claims later data complete',
    () {
      final table = HomeWidgetTable.resolve(
        id: 't',
        name: '课表',
        schedule: sample(),
        now: DateTime(2026, 10, 19),
        maxCourses: 1,
      );
      expect(table.courses.length, 1);
      expect(table.validUntil, DateTime(2026, 10, 20, 9));
      expect(table.toJson()['revision'], 7);
    },
  );
  test(
    'binding follows active table, fixed missing table does not fall back',
    () {
      final a = HomeWidgetTable.resolve(
        id: 'a',
        name: '一',
        schedule: sample(),
        now: DateTime(2026, 10, 19),
      );
      final b = HomeWidgetTable.resolve(
        id: 'b',
        name: '二',
        schedule: sample(),
        now: DateTime(2026, 10, 19),
      );
      expect(HomeWidgetTable.bound([a, b], activeId: 'b')?.id, 'b');
      expect(
        HomeWidgetTable.bound([a, b], activeId: 'b', fixedId: 'a')?.id,
        'a',
      );
      expect(HomeWidgetTable.bound([b], activeId: 'b', fixedId: 'a'), isNull);
    },
  );
}
