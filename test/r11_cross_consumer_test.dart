// R11 C02 / T3: after one edit, home (at), week, reminders, widget and AI
// query all read the same resolved occurrence. Synthetic data only.
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';
import 'package:ruqiclass_p0/domain/reminder_plan.dart';
import 'package:ruqiclass_p0/domain/schedule_editing.dart';
import 'package:ruqiclass_p0/home_widgets/home_widget_plan.dart';
import 'package:ruqiclass_p0/local_preferences.dart';

void main() {
  test('one move is visible identically to home, week, reminders, widget and AI', () {
    final term = TeachingTerm(id: 't', firstMonday: CalendarDate(2026, 9, 7), totalWeeks: 18);
    final base = ScheduleSnapshot(
      term: term,
      periods: [PeriodSlot(id: 'p1', label: '第 1 节', startMinute: 480, endMinute: 525, order: 0)],
      courses: [Course(id: 'c', fullName: '数据结构', room: '信息楼 406'), Course(id: 'd', fullName: '体育')],
      rules: [
        MeetingRule(id: 'free', courseId: 'c', weekday: 1, startMinute: 545, endMinute: 635, weeks: WeekPattern.range(1, 18)),
        MeetingRule(id: 'legacy', courseId: 'd', weekday: 1, slotId: 'p1', weeks: WeekPattern.range(1, 18)),
      ],
    );
    final monday = CalendarDate(2026, 9, 14);
    final edited = ScheduleEditing.putChange(
      base,
      OccurrenceChange.replace(ruleId: 'free', originalDate: monday, revision: 1, actualDate: CalendarDate(2026, 9, 15), startMinute: 840, endMinute: 930, roomOverride: '实验楼 101'),
    );
    final now = DateTime(2026, 9, 15, 13, 0);
    final resolver = OccurrenceResolver(edited);
    final target = resolver.allOccurrences().singleWhere((o) => o.originId == 'free@2026-09-14');
    // Home
    expect(resolver.at(now).next?.originId, target.originId);
    // Week view
    final week = resolver.forTeachingWeek(2);
    expect(week.where((o) => o.originId == target.originId).single.actualDate, CalendarDate(2026, 9, 15));
    expect(week.any((o) => o.originId == target.originId && o.actualDate == monday), isFalse);
    // Reminders
    final plan = ReminderPlan.fromSchedule(edited, const LocalPreferences(remindersEnabled: true, remindBefore: true));
    final events = plan.events.where((e) => e.originId == target.originId).toList();
    expect(events, isNotEmpty);
    // Widget
    final table = HomeWidgetTable.resolve(id: 'default', name: '我的课表', schedule: edited, now: now);
    final w = table.at(now).next!;
    expect((w.originId, w.room, w.start), (target.originId, '实验楼 101', DateTime(2026, 9, 15, 14)));
    // AI read tool
    final ai = AiScheduleContext(edited, 'default', '我的课表').query({'first': '2026-09-14', 'last': '2026-09-15'});
    final rows = (ai.data['courses'] as List).cast<Map>();
    final row = rows.singleWhere((r) => r['ref'] == target.originId);
    expect((row['date'], row['start'], row['end'], row['room']), ('2026-09-15', '14:00', '15:30', '实验楼 101'));
    expect(rows.where((r) => r['ref'] == target.originId).length, 1);
  });
}
