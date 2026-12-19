import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart' as path;
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';

ScheduleSnapshot _sample({int revision = 0, String ruleId = 'R1'}) {
  final origin = CalendarDate(2026, 10, 5);
  return ScheduleSnapshot(
    revision: revision,
    term: TeachingTerm(
      id: 'term',
      firstMonday: CalendarDate(2026, 9, 21),
      totalWeeks: 20,
    ),
    periods: [
      PeriodSlot(
        id: 'slot',
        label: '1–2',
        startMinute: 510,
        endMinute: 600,
        order: 0,
      ),
    ],
    courses: [
      Course(
        id: 'course',
        fullName: '合成课程',
        room: '默认教室',
        colorValue: 0xFFBBDDEE,
      ),
    ],
    rules: [
      MeetingRule(
        id: ruleId,
        courseId: 'course',
        weekday: 1,
        slotId: 'slot',
        weeks: WeekPattern.custom({3, 5}),
        roomOverride: '安排教室',
      ),
    ],
    changes: [
      OccurrenceChange.replace(
        ruleId: ruleId,
        originalDate: origin,
        revision: 1,
        actualDate: CalendarDate(2026, 10, 7),
        startMinute: 870,
        endMinute: 960,
        roomOverride: '单次教室',
      ),
    ],
    additions: [
      AddedOccurrence(
        id: 'ADD-1',
        courseId: 'course',
        actualDate: CalendarDate(2026, 10, 8),
        startMinute: 600,
        endMinute: 640,
      ),
    ],
  );
}

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'empty database has no fabricated term; saved data survives reopen',
    () async {
      final dbPath = path.join(
        Directory.systemTemp.path,
        'p1_storage_reopen_test.db',
      );
      await databaseFactoryFfi.deleteDatabase(dbPath);
      final repo = await SqliteScheduleRepository.open(
        path: dbPath,
        factory: databaseFactoryFfi,
      );
      final empty = await repo.load();
      expect(empty.term, isNull);
      expect(empty.courses, isEmpty);
      expect(empty.revision, 0);

      expect(await repo.save(_sample()), 1);
      await repo.close();

      final reopened = await SqliteScheduleRepository.open(
        path: dbPath,
        factory: databaseFactoryFfi,
      );
      final loaded = await reopened.load();
      expect(loaded.revision, 1);
      expect(loaded.term?.firstMonday, CalendarDate(2026, 9, 21));
      expect(loaded.rules.single.weeks.customWeeks, [3, 5]);
      expect(loaded.courses.single.room, '默认教室');
      final resolver = OccurrenceResolver(loaded);
      expect(resolver.forDate(CalendarDate(2026, 10, 5)), isEmpty);
      expect(resolver.forDate(CalendarDate(2026, 10, 7)).single.room, '单次教室');
      expect(
        resolver.forDate(CalendarDate(2026, 10, 8)).single.originId,
        'ADD-1',
      );
      await reopened.close();
      await databaseFactoryFfi.deleteDatabase(dbPath);
    },
  );

  test(
    'stale writer and SQL failure cannot partially replace saved data',
    () async {
      final dbPath = path.join(
        Directory.systemTemp.path,
        'p1_storage_rollback_test.db',
      );
      await databaseFactoryFfi.deleteDatabase(dbPath);
      final repo = await SqliteScheduleRepository.open(
        path: dbPath,
        factory: databaseFactoryFfi,
      );
      expect(await repo.save(_sample()), 1);
      await expectLater(
        repo.save(_sample()),
        throwsA(isA<StaleScheduleRevision>()),
      );

      await repo.close();
      final raw = await databaseFactoryFfi.openDatabase(dbPath);
      await raw.execute('''
      CREATE TRIGGER force_rule_failure BEFORE INSERT ON meeting_rules
      WHEN NEW.id = 'break' BEGIN SELECT RAISE(FAIL, 'forced failure'); END
    ''');
      await raw.close();
      final doomed = await SqliteScheduleRepository.open(
        path: dbPath,
        factory: databaseFactoryFfi,
      );

      await expectLater(
        doomed.save(_sample(revision: 1, ruleId: 'break')),
        throwsA(isA<DatabaseException>()),
      );
      await doomed.close();

      final reopened = await SqliteScheduleRepository.open(
        path: dbPath,
        factory: databaseFactoryFfi,
      );
      final loaded = await reopened.load();
      expect(loaded.revision, 1);
      expect(loaded.rules.single.id, 'R1');
      expect(loaded.changes.single.originId, 'R1@2026-10-05');
      await reopened.close();
      await databaseFactoryFfi.deleteDatabase(dbPath);
    },
  );

  test(
    'newer database schema is rejected without erasing course data',
    () async {
      final dbPath = path.join(
        Directory.systemTemp.path,
        'p3_future_schema_test.db',
      );
      await databaseFactoryFfi.deleteDatabase(dbPath);
      final repo = await SqliteScheduleRepository.open(
        path: dbPath,
        factory: databaseFactoryFfi,
      );
      expect(await repo.save(_sample()), 1);
      await repo.close();

      final futureVersion = await databaseFactoryFfi.openDatabase(dbPath);
      final futureSchema = SqliteScheduleRepository.schemaVersion + 1;
      await futureVersion.execute('PRAGMA user_version = $futureSchema');
      await futureVersion.close();

      await expectLater(
        SqliteScheduleRepository.open(
          path: dbPath,
          factory: databaseFactoryFfi,
        ),
        throwsA(isA<StateError>()),
      );

      final unchanged = await databaseFactoryFfi.openDatabase(dbPath);
      final version = await unchanged.rawQuery('PRAGMA user_version');
      expect(version.single.values.single, futureSchema);
      final courses = await unchanged.query('courses', columns: ['full_name']);
      expect(courses.single['full_name'], '合成课程');
      final metadata = await unchanged.query('metadata');
      expect(metadata.single['revision'], 1);
      await unchanged.close();
      await databaseFactoryFfi.deleteDatabase(dbPath);
    },
  );
}
