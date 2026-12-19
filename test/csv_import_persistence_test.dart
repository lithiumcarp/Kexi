import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/csv_import.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';

import 'csv_import_test.dart' show fixture, newId, header;

void main() {
  setUpAll(sqfliteFfiInit);
  test(
    'CSV batch SQL failure rolls back earlier inserts and original data',
    () async {
      final folder = Directory.systemTemp.createTempSync('csv_atomic_');
      final dbPath = path.join(folder.path, 'schedule.db');
      final repo = await SqliteScheduleRepository.open(
        path: dbPath,
        factory: databaseFactoryFfi,
      );
      try {
        final base = fixture();
        await repo.save(
          ScheduleSnapshot(
            term: base.term,
            periods: base.periods,
            courses: [Course(id: 'old', fullName: '已存课程')],
            rules: [
              MeetingRule(
                id: 'old-rule',
                courseId: 'old',
                weekday: 4,
                slotId: 'a',
                weeks: WeekPattern.range(1, 20),
              ),
            ],
          ),
        );
        final original = (await repo.load());
        final db = await databaseFactoryFfi.openDatabase(dbPath);
        await db.execute(
          "CREATE TRIGGER reject_csv BEFORE INSERT ON meeting_rules WHEN NEW.weekday=2 BEGIN SELECT RAISE(ABORT,'synthetic batch failure'); END",
        );
        final plan = CsvImport.plan(
          original,
          CsvImport.read('$header新增A,1,1,1-16,,\n新增B,2,2,1-16,,\n'),
          newId,
        );
        expect(plan.canCommit, true);
        await expectLater(
          repo.save(plan.draft),
          throwsA(isA<DatabaseException>()),
        );
        final after = (await repo.load());
        expect(after.revision, original.revision);
        expect(after.courses.map((c) => c.id), ['old']);
        expect(after.rules.map((r) => r.id), ['old-rule']);
        expect(
          after.periods.map((p) => p.id),
          original.periods.map((p) => p.id),
        );
        expect(
          (await db.rawQuery('PRAGMA integrity_check')).single.values.single,
          'ok',
        );
      } finally {
        await repo.close();
        folder.deleteSync(recursive: true);
      }
    },
  );
  test('CSV conflict checks moved instances on actual target date', () {
    final base = fixture();
    final original = CalendarDate(2026, 10, 5);
    final moved = ScheduleSnapshot(
      term: base.term,
      periods: base.periods,
      courses: [Course(id: 'c', fullName: '调课课程')],
      rules: [
        MeetingRule(
          id: 'r',
          courseId: 'c',
          weekday: 1,
          slotId: 'a',
          weeks: WeekPattern.range(1, 1),
        ),
      ],
      changes: [
        OccurrenceChange.replace(
          ruleId: 'r',
          originalDate: original,
          revision: 1,
          actualDate: original.addDays(1),
        ),
      ],
    );
    expect(
      CsvImport.plan(
        moved,
        CsvImport.read('$header新增,2,1,1,,\n'),
        newId,
      ).canCommit,
      false,
    );
    expect(
      CsvImport.plan(
        moved,
        CsvImport.read('$header新增,1,1,1,,\n'),
        newId,
      ).canCommit,
      true,
    );
  });
}
