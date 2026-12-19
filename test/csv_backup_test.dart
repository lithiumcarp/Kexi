import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/csv_backup.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';

ScheduleSnapshot backupFixture() => ScheduleSnapshot(
  revision: 27,
  term: TeachingTerm(
    id: 'term-original',
    firstMonday: CalendarDate(2026, 10, 5),
    totalWeeks: 4,
  ),
  periods: [
    PeriodSlot(
      id: 'p',
      label: '第1节',
      startMinute: 480,
      endMinute: 525,
      order: 0,
      session: SchoolSession.morning,
    ),
  ],
  courses: [
    Course(
      id: 'c',
      fullName: '=SUM(1,2)\r\n"课程"',
      shortName: '',
      teacher: '',
      room: null,
      colorValue: 0xFFF8E5E2,
    ),
  ],
  rules: [
    MeetingRule(
      id: 'odd',
      courseId: 'c',
      weekday: 1,
      slotId: 'p',
      weeks: WeekPattern.odd(1, 4),
      teacherOverride: '@教师',
    ),
    MeetingRule(
      id: 'even',
      courseId: 'c',
      weekday: 2,
      slotId: 'p',
      weeks: WeekPattern.even(2, 4),
      roomOverride: '',
    ),
    MeetingRule(
      id: 'custom',
      courseId: 'c',
      weekday: 3,
      slotId: 'p',
      weeks: WeekPattern.custom({1, 4}),
    ),
  ],
  changes: [
    OccurrenceChange.cancel(
      ruleId: 'odd',
      originalDate: CalendarDate(2026, 10, 5),
      revision: 4,
    ),
    OccurrenceChange.replace(
      ruleId: 'even',
      originalDate: CalendarDate(2026, 10, 13),
      revision: 8,
      actualDate: CalendarDate(2026, 10, 26),
      startMinute: 550,
      endMinute: 595,
      teacherOverride: '',
      roomOverride: '新教室',
    ),
  ],
  additions: [
    AddedOccurrence(
      id: 'extra',
      courseId: 'c',
      actualDate: CalendarDate(2026, 10, 8),
      startMinute: 900,
      endMinute: 945,
      roomOverride: '补课地点',
    ),
  ],
);

void main() {
  test('export refuses fields it cannot subsequently restore', () {
    final valid = backupFixture();
    final tooLong = ScheduleSnapshot(
      term: valid.term,
      courses: [Course(id: 'long', fullName: '长' * 16385)],
    );
    expect(() => CsvBackup.encode(tooLong), throwsFormatException);
    final nul = ScheduleSnapshot(
      term: valid.term,
      courses: [Course(id: 'nul', fullName: '课程\u0000名称')],
    );
    expect(() => CsvBackup.encode(nul), throwsFormatException);
  });
  test('complete CSV roundtrip retains IDs, nullable values, colors and actual occurrence identities', () {
    final source = backupFixture();
    final csv = CsvBackup.encode(source);
    final restored = CsvBackup.decode(csv);
    expect(restored.term!.id, 'term-original');
    expect(restored.term!.totalWeeks, 4);
    expect(restored.courses.single.fullName, source.courses.single.fullName);
    expect(restored.courses.single.shortName, '');
    expect(restored.courses.single.teacher, '');
    expect(restored.courses.single.room, isNull);
    expect(restored.courses.single.colorValue, 0xFFF8E5E2);
    expect(restored.periods.single.id, 'p');
    expect(restored.periods.single.session, SchoolSession.morning);
    expect(restored.rules[1].roomOverride, '');
    expect(restored.changes[1].revision, 8);
    expect(restored.changes[1].originalDate, CalendarDate(2026, 10, 13));
    for (var week = 1; week <= 4; week++) {
      List<String> facts(ScheduleSnapshot s) => OccurrenceResolver(s)
          .forTeachingWeek(week)
          .map(
            (o) =>
                '${o.originId}/${o.actualDate}/${o.startMinute}/${o.endMinute}/${o.teacher}/${o.room}/${o.colorValue}',
          )
          .toList();
      expect(facts(restored), facts(source));
    }
    expect(csv.contains("'=SUM"), isTrue);
    expect(CsvBackup.encode(restored), csv);
    final current = ScheduleSnapshot(revision: 99);
    expect(CsvBackup.forRestore(restored, current).revision, 99);
  });
  test(
    'truncated, edited, wrong-version and ordinary course files cannot restore',
    () {
      final csv = CsvBackup.encode(backupFixture());
      for (final bad in [
        csv.substring(0, csv.lastIndexOf('\r\n', csv.length - 3) + 2),
        csv.replaceFirst('新教室', '篡改'),
        csv.replaceFirst('"1",', '"9",'),
        '课程名称,星期,课时,教学周\n示例,周一,1,全学期',
      ]) {
        expect(() => CsvBackup.decode(bad), throwsFormatException);
      }
    },
  );
}
