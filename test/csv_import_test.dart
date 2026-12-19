import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/period_naming.dart';
import 'package:ruqiclass_p0/domain/csv_import.dart';

ScheduleSnapshot fixture() => ScheduleSnapshot(
  term: TeachingTerm(
    id: 't',
    firstMonday: CalendarDate(2026, 10, 5),
    totalWeeks: 20,
  ),
  periods: [
    PeriodSlot(
      id: 'early',
      label: '早读',
      startMinute: 420,
      endMinute: 450,
      order: 0,
      session: SchoolSession.earlyReading,
    ),
    PeriodSlot(
      id: 'a',
      label: '自定义旧名',
      startMinute: 480,
      endMinute: 525,
      order: 1,
      session: SchoolSession.morning,
    ),
    PeriodSlot(
      id: 'b',
      label: '第99节',
      startMinute: 535,
      endMinute: 580,
      order: 2,
      session: SchoolSession.morning,
    ),
    PeriodSlot(
      id: 'night',
      label: '晚自习',
      startMinute: 1140,
      endMinute: 1200,
      order: 3,
      session: SchoolSession.eveningStudy,
    ),
  ],
);
int sequence = 0;
String newId(String prefix) => '$prefix-${sequence++}';
const header = '课程名称,星期,课时,教学周,教师,教室\n';
void main() {
  test('canonical numbering skips optional groups and retains identities and times', () {
    final periods = canonicalPeriods(fixture().periods);
    expect(periods.map((p) => p.label), ['早读', '第 1 节', '第 2 节', '晚自习']);
    expect(periods.map((p) => p.id), ['early', 'a', 'b', 'night']);
    expect(periods[1].startMinute, 480);
  });
  test('BOM CRLF quoted commas escaped quote multiline and physical line numbers', () {
    final rows = CsvImport.read(
      '\ufeff${header.replaceAll('\n', '\r\n')}"示例,课程",周一,第1节,1-16,"张""老师","A\r\n203"\r\n示例B,2,晚自习,"1,3,5",,\r\n',
    );
    expect(rows.length, 2);
    expect(rows[0].name, '示例,课程');
    expect(rows[0].teacher, '张"老师');
    expect(rows[0].room, 'A\n203');
    expect(rows[1].line, 4);
  });
  test(
    'period ranges expand explicitly and odd even custom match teaching weeks',
    () {
      final rows = CsvImport.read(
        '$header数学,周一,1-2,1-15单周,,\n阅读,周二,早读,2-16双周,,\n晚课,周三,晚自习,"1,3,5",,\n',
      );
      final plan = CsvImport.plan(fixture(), rows, newId);
      expect(plan.canCommit, true);
      expect(plan.draft.rules.length, 4);
      expect(plan.draft.rules.first.weeks.contains(3), true);
      expect(plan.draft.rules.first.weeks.contains(2), false);
      expect(plan.draft.rules.last.weeks.contains(3), true);
      expect(plan.draft.rules.last.weeks.contains(4), false);
    },
  );
  test('invalid row needs correction or explicit exclusion and is diagnosed by line', () {
    final rows = CsvImport.read('$header课程,周九,13,1-99,,\n');
    final plan = CsvImport.plan(fixture(), rows, newId);
    expect(plan.canCommit, false);
    expect(plan.rows.single.issues.join(' '), contains('星期'));
    final corrected = rows.single.copyWith(
      weekday: '周一',
      periods: '1',
      weeks: '1-16',
    );
    expect(CsvImport.plan(fixture(), [corrected], newId).canCommit, true);
    expect(
      CsvImport.plan(fixture(), [
        rows.single.copyWith(included: false),
      ], newId).draft.rules,
      isEmpty,
    );
  });
  test('duplicate detection effective overrides and same-name reuse preserves existing defaults', () {
    final first = CsvImport.plan(
      fixture(),
      CsvImport.read('$header数学,1,1,1-16,张老师,A203\n'),
      newId,
    ).draft;
    final duplicate = CsvImport.plan(
      first,
      CsvImport.read('$header数学,周一,第1节,1-16,张老师,A203\n'),
      newId,
    );
    expect(duplicate.rows.single.duplicate, true);
    expect(duplicate.draft.rules.length, 1);
    final reused = CsvImport.plan(
      first,
      CsvImport.read('$header数学,2,2,1-16,李老师,B105\n'),
      newId,
    );
    expect(reused.canCommit, true);
    expect(reused.reusedCourses.length, 1);
    expect(reused.draft.courses.length, 1);
    expect(reused.draft.courses.single.teacher, '张老师');
    expect(reused.draft.rules.last.teacherOverride, '李老师');
  });
  test(
    'real conflicts block selected rows while mutually exclusive weeks do not',
    () {
      final rows = CsvImport.read('$header课程A,1,1,1-8,,\n课程B,1,1,9-16,,\n');
      expect(CsvImport.plan(fixture(), rows, newId).canCommit, true);
      final conflict = CsvImport.plan(fixture(), [
        rows[0],
        rows[1].copyWith(weeks: '8-16'),
      ], newId);
      expect(conflict.canCommit, false);
      expect(
        conflict.rows.every((r) => r.issues.any((s) => s.contains('冲突'))),
        true,
      );
    },
  );
  test('missing headers malformed quotation oversize and too many rows fail before planning', () {
    expect(() => CsvImport.read('课程,星期\nA,1'), throwsFormatException);
    expect(() => CsvImport.read('$header"不闭合,1,1,1-16'), throwsFormatException);
    expect(
      () =>
          CsvImport.read('${header}A,1,1,1,,${List.filled(513, 'a').join()}\n'),
      throwsFormatException,
    );
    expect(
      () => CsvImport.read(header + List.filled(501, 'A,1,1,1,,\n').join()),
      throwsFormatException,
    );
  });
}
