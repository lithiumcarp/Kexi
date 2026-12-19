import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/home_widgets/home_widget_plan.dart';

void main() {
  test('unconfigured calendar can publish an empty widget cache', () {
    final plan = HomeWidgetTable.resolve(
      id: 'empty',
      name: '课表',
      now: DateTime(2026, 10, 24),
      schedule: ScheduleSnapshot(
        term: null,
        periods: [],
        courses: [],
        rules: [],
      ),
    ).toJson();
    expect(plan.containsKey('termFirstMondayLocal'), isFalse);
    expect(plan['termTotalWeeks'], 0);
    expect(plan['courses'], isEmpty);
  });
  test('widget cache carries calendar dates for teaching-week footer after restart', () {
    final plan = HomeWidgetTable.resolve(
      id: 'calendar',
      name: '课表',
      now: DateTime(2026, 10, 24, 9, 2),
      schedule: ScheduleSnapshot(
        term: TeachingTerm(
          id: 'term',
          firstMonday: CalendarDate(2026, 9, 7),
          totalWeeks: 19,
        ),
        periods: const [],
        courses: const [],
        rules: const [],
      ),
    ).toJson();
    expect(plan['termFirstMondayLocal'], '2026-09-07T00:00:00');
    expect(plan['termTotalWeeks'], 19);
  });
}
