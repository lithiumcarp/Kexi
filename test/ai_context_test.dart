import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';

void main() {
  test('ordinary chat does not disclose timetable metadata', () {
    final c = AiScheduleContext(ScheduleSnapshot(), 'id', '秘密课表');
    expect(
      c.instructions(DateTime(2026, 10, 13), false),
      isNot(contains('秘密课表')),
    );
  });
  test('query is bounded and only exposes resolved courses with explicit empty state', () {
    final context = AiScheduleContext(ScheduleSnapshot(), 'id', '演示');
    final result = context.query({'first': '2026-10-13', 'last': '2026-10-13'});
    expect(result.rows, isEmpty);
    expect(result.data['first'], '2026-10-13');
    expect(
      () => context.query({'first': '2026-10-13', 'last': '2026-12-13'}),
      throwsArgumentError,
    );
    expect(
      () => context.query({'first': '2026-02-30', 'last': '2026-02-30'}),
      throwsArgumentError,
    );
    expect(
      () => context.query({'sql': 'delete from courses'}),
      throwsArgumentError,
    );
    expect(CalendarDate.parse('2026-10-13').weekday, 2);
  });
}
