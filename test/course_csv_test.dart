import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/course_csv.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';
import 'package:ruqiclass_p0/importing/import_document.dart';
import 'package:ruqiclass_p0/importing/import_plan.dart';

import 'csv_backup_test.dart' show backupFixture;

void main() {
  test('editable export preserves resolved times, cancelled and moved classes', () {
    final source = backupFixture();
    final text = CourseCsv.encode(source);
    final doc = parseSmartImport(
      SmartImportRequest(name: '课程.csv', text: text),
    );
    expect(doc.firstMonday, source.term!.firstMonday);
    expect(doc.periods.length, source.periods.length);
    expect(
      doc.rows.every((row) => row.issues.isEmpty),
      isTrue,
      reason: doc.rows.map((row) => row.issues).toString(),
    );
    expect(
      doc.rows.every(
        (row) =>
            row.course.name ==
            source.courses.single.fullName.replaceAll('\r\n', '\n'),
      ),
      isTrue,
    );
    var index = 0;
    final plan = SmartImportPlanner.plan(
      current: ScheduleSnapshot(),
      rows: doc.rows,
      term: source.term!,
      periods: doc.periods,
      newId: (prefix) => '$prefix-${index++}',
    );
    expect(
      plan.canCommit,
      isTrue,
      reason: plan.rows.map((r) => r.issues).toString(),
    );
    List<String> facts(ScheduleSnapshot snapshot) =>
        OccurrenceResolver(snapshot)
            .allOccurrences()
            .map(
              (o) =>
                  '${o.actualDate}/${o.startMinute}/${o.endMinute}/${o.title.replaceAll('\r\n', '\n')}/${o.teacher ?? ''}/${o.room ?? ''}',
            )
            .toList()
          ..sort();
    expect(facts(plan.draft), facts(source));
    expect(text, contains("'=SUM"));
  });

  test('required and optional annotations on headers are recognized', () {
    final doc = parseSmartImport(
      const SmartImportRequest(
        name: 'courses.csv',
        text: '课程名称（必填）,星期（必填）,开始时间（必填）,结束时间（必填）,教学周（必填）,地点（可选）\n数学,周一,08:00,08:45,1-16,A201\n',
      ),
    );
    expect(doc.rows.single.course.name, '数学');
    expect(doc.rows.single.course.room, 'A201');
    expect(doc.rows.single.issues, isEmpty);
  });
}
