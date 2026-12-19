import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/csv_import.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';

import 'csv_import_test.dart' show fixture, newId, header;

void main() {
  test('shared resolver can stop conflict traversal after one sample', () {
    final base = fixture();
    final schedule = ScheduleSnapshot(
      term: base.term,
      periods: base.periods,
      courses: [Course(id: 'c', fullName: '课程')],
      rules: [
        MeetingRule(
          id: 'a',
          courseId: 'c',
          weekday: 1,
          slotId: 'a',
          weeks: WeekPattern.range(1, 20),
        ),
        MeetingRule(
          id: 'b',
          courseId: 'c',
          weekday: 1,
          slotId: 'a',
          weeks: WeekPattern.range(1, 20),
        ),
      ],
    );
    expect(OccurrenceResolver(schedule).conflictSamples().take(1).length, 1);
    expect(OccurrenceResolver(schedule).findConflicts().length, 20);
  });
  test('500 conflicting rows remain bounded and fixable instead of allocating all pairs', () {
    final base = fixture();
    final schedule = ScheduleSnapshot(
      term: TeachingTerm(
        id: 't',
        firstMonday: base.term!.firstMonday,
        totalWeeks: 60,
      ),
      periods: base.periods,
    );
    final rows = CsvImport.read(
      '$header${List.generate(500, (i) => '课程$i,1,1,全学期,,\n').join()}',
    );
    final watch = Stopwatch()..start();
    final plan = CsvImport.plan(schedule, rows, newId);
    watch.stop();
    expect(plan.canCommit, false);
    expect(
      plan.rows.every((r) => r.issues.isNotEmpty && r.issues.length <= 3),
      true,
    );
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    final expanded = CsvImport.plan(
      schedule,
      rows.map((r) => r.copyWith(periods: '1-2')).toList(),
      newId,
    );
    expect(expanded.addedMeetings, lessThanOrEqualTo(500));
    expect(
      expanded.rows.any((r) => r.issues.any((s) => s.contains('500条'))),
      true,
    );
  });
}
