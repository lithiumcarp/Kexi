import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/schedule_editing.dart';

ScheduleSnapshot multiSample({int revision = 0}) => ScheduleSnapshot(
  revision: revision,
  term: TeachingTerm(
    id: 'term',
    firstMonday: CalendarDate(2026, 9, 28),
    totalWeeks: 20,
  ),
  periods: [
    PeriodSlot(
      id: 'slot',
      label: '第 1 节',
      startMinute: 480,
      endMinute: 525,
      order: 0,
    ),
  ],
  courses: [Course(id: 'c', fullName: '合成原课程', colorValue: 0xFFE6F0FF)],
  rules: [
    MeetingRule(
      id: 'r',
      courseId: 'c',
      weekday: 1,
      slotId: 'slot',
      weeks: WeekPattern.range(1, 20),
    ),
  ],
  changes: [
    OccurrenceChange.cancel(
      ruleId: 'r',
      originalDate: CalendarDate(2026, 10, 5),
      revision: 1,
    ),
  ],
  additions: [
    AddedOccurrence(
      id: 'a',
      courseId: 'c',
      actualDate: CalendarDate(2026, 10, 9),
      startMinute: 600,
      endMinute: 645,
    ),
  ],
);

void main() {
  setUpAll(sqfliteFfiInit);
  late Directory dir;
  late SqliteScheduleRepository repo;
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('multi_timetable_');
    repo = await SqliteScheduleRepository.open(
      path: '${dir.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
    await repo.save(multiSample());
  });
  tearDown(() async {
    await repo.close();
    dir.deleteSync(recursive: true);
  });

  test(
    'clone/edit/switch/reopen preserve independent complete schedules',
    () async {
      final old = await repo.load();
      await repo.createTimetable('second', '副课表', copyCurrent: true);
      var state = await repo.loadState();
      expect(state.activeId, 'second');
      expect(state.timetables.length, 2);
      expect(state.snapshot.changes.length, 1);
      expect(state.snapshot.additions.length, 1);
      await repo.save(
        ScheduleEditing.updateCourse(
          state.snapshot,
          Course(id: 'c', fullName: '副课表课程'),
        ),
      );
      await repo.switchTimetable('default');
      expect((await repo.load()).courses.single.fullName, '合成原课程');
      expect(
        (await repo.load()).changes.single.originalDate,
        old.changes.single.originalDate,
      );
      await expectLater(repo.save(old), throwsA(isA<StaleScheduleRevision>()));
      await repo.switchTimetable('second');
      await repo.close();
      repo = await SqliteScheduleRepository.open(
        path: '${dir.path}/schedule.db',
        factory: databaseFactoryFfi,
      );
      state = await repo.loadState();
      expect(state.activeId, 'second');
      expect(state.snapshot.courses.single.fullName, '副课表课程');
      await repo.createTimetable('empty', '新课表');
      expect((await repo.load()).term, isNull);
      await repo.deleteTimetable('empty');
      expect((await repo.load()).term, isNotNull);
      await repo.deleteTimetable('second');
      await expectLater(repo.deleteTimetable('default'), throwsStateError);
      await repo.renameTimetable('default', '保留课表');
      expect((await repo.loadState()).timetables.single.name, '保留课表');
    },
  );

  test(
    'switch failure and corrupt destination roll back active data and revision',
    () async {
      await repo.createTimetable('second', '副课表', copyCurrent: true);
      await repo.switchTimetable('default');
      final before = await repo.load();
      final raw = await databaseFactoryFfi.openDatabase(
        '${dir.path}/schedule.db',
      );
      await raw.execute(
        "CREATE TRIGGER reject_switch BEFORE UPDATE ON active_timetable BEGIN SELECT RAISE(FAIL, 'switch rejected'); END",
      );
      await expectLater(
        repo.switchTimetable('second'),
        throwsA(isA<DatabaseException>()),
      );
      expect((await repo.loadState()).activeId, 'default');
      expect((await repo.load()).revision, before.revision);
      await raw.execute('DROP TRIGGER reject_switch');
      await raw.update(
        'timetables',
        {'payload': 'invalid-json'},
        where: 'id=?',
        whereArgs: ['second'],
      );
      await expectLater(
        repo.switchTimetable('second'),
        throwsA(isA<FormatException>()),
      );
      expect((await repo.load()).courses.single.fullName, '合成原课程');
      expect((await repo.loadState()).activeId, 'default');
    },
  );

  test(
    'names are trimmed bounded and unique without partial catalog writes',
    () async {
      final created = await repo.createTimetable('second', '  English  ');
      expect(created.timetables.last.name, 'English');
      for (final name in ['', '   ', List.filled(25, '字').join(), 'english']) {
        await expectLater(
          repo.createTimetable('bad', name),
          throwsArgumentError,
        );
        expect((await repo.loadState()).timetables.length, 2);
      }
      await expectLater(
        repo.renameTimetable('default', ' ENGLISH '),
        throwsArgumentError,
      );
      await expectLater(
        repo.createTimetable('second', '另一课表'),
        throwsArgumentError,
      );
      await expectLater(repo.switchTimetable('missing'), throwsStateError);
      expect((await repo.loadState()).activeId, 'second');
      expect((await repo.load()).revision, created.snapshot.revision);
      final renamed = await repo.renameTimetable('second', '  英文  ');
      expect(renamed.timetables.last.name, '英文');
      expect(renamed.snapshot.revision, greaterThan(created.snapshot.revision));
    },
  );

  test(
    'save archive failure rolls back schedule payload and global revision',
    () async {
      final before = await repo.load();
      final raw = await databaseFactoryFfi.openDatabase(
        '${dir.path}/schedule.db',
      );
      final payload = (await raw.query('timetables')).single['payload'];
      await raw.execute(
        "CREATE TRIGGER reject_archive BEFORE UPDATE ON timetables BEGIN SELECT RAISE(FAIL, 'archive rejected'); END",
      );
      await expectLater(
        repo.save(
          ScheduleEditing.updateCourse(
            before,
            Course(id: 'c', fullName: '不能保存'),
          ),
        ),
        throwsA(isA<DatabaseException>()),
      );
      expect((await repo.load()).courses.single.fullName, '合成原课程');
      expect((await repo.load()).revision, before.revision);
      expect((await raw.query('timetables')).single['payload'], payload);
      await raw.execute('DROP TRIGGER reject_archive');
    },
  );

  test('invalid complete payload is rejected and active deletion restores first remaining timetable', () async {
    await repo.createTimetable('second', '副课表', copyCurrent: true);
    await repo.createTimetable('third', '第三课表', copyCurrent: true);
    await repo.switchTimetable('default');
    final raw = await databaseFactoryFfi.openDatabase(
      '${dir.path}/schedule.db',
    );
    final second = (await raw.query(
      'timetables',
      where: 'id = ?',
      whereArgs: ['second'],
    )).single;
    final originalPayload = second['payload'];
    final badPayload =
        jsonDecode(originalPayload as String) as Map<String, dynamic>;
    (badPayload['tables']['period_slots'] as List).single['end_minute'] = 400;
    await raw.update(
      'timetables',
      {'payload': jsonEncode(badPayload)},
      where: 'id = ?',
      whereArgs: ['second'],
    );
    final revision = (await repo.load()).revision;
    await expectLater(repo.deleteTimetable('default'), throwsArgumentError);
    expect((await repo.loadState()).timetables.map((t) => t.id), [
      'default',
      'second',
      'third',
    ]);
    expect((await repo.load()).revision, revision);
    await raw.update(
      'timetables',
      {'payload': originalPayload},
      where: 'id = ?',
      whereArgs: ['second'],
    );
    final deleted = await repo.deleteTimetable('default');
    expect(deleted.activeId, 'second');
    expect(deleted.snapshot.courses.single.fullName, '合成原课程');
    expect(deleted.snapshot.revision, revision + 1);
    await repo.deleteTimetable('third');
    await expectLater(repo.deleteTimetable('second'), throwsStateError);
  });

  test(
    'v2 migration preserves all raw schedule rows and global revision',
    () async {
      await repo.close();
      final raw = await databaseFactoryFfi.openDatabase(
        '${dir.path}/schedule.db',
      );
      const tables = [
        'terms',
        'period_slots',
        'courses',
        'meeting_rules',
        'occurrence_changes',
        'added_occurrences',
      ];
      final before = {
        for (final table in tables) table: await raw.query(table),
      };
      for (final table in [
        'import_batches',
        'import_drafts',
        'import_recipes',
      ]) {
        await raw.execute('DROP TABLE $table');
      }
      await raw.execute('DROP TABLE ai_schedule_actions');
      await raw.execute('DROP TABLE active_timetable');
      await raw.execute('DROP TABLE timetables');
      await raw.execute('PRAGMA user_version = 2');
      await raw.close();
      repo = await SqliteScheduleRepository.open(
        path: '${dir.path}/schedule.db',
        factory: databaseFactoryFfi,
      );
      final state = await repo.loadState();
      expect(state.activeId, 'default');
      expect(state.timetables.single.name, '我的课表');
      expect(state.snapshot.revision, 1);
      final check = await databaseFactoryFfi.openDatabase(
        '${dir.path}/schedule.db',
      );
      for (final table in tables) {
        expect(await check.query(table), before[table]);
      }
      final payload = jsonDecode(
        (await check.query('timetables')).single['payload'] as String,
      ) as Map<String, dynamic>;
      expect(payload['schemaVersion'], 1);
      expect(payload['tables'], before);
      expect(payload.containsKey('revision'), isFalse);
      await repo.createTimetable('second', '迁移副本', copyCurrent: true);
      await repo.switchTimetable('default');
      expect((await repo.load()).changes.single.originId, 'r@2026-10-05');
    },
  );

  test(
    'restore rejects mismatched original identity without changing source',
    () async {
      await repo.createTimetable('second', '副课表', copyCurrent: true);
      await repo.switchTimetable('default');
      final before = await repo.load();
      final raw = await databaseFactoryFfi.openDatabase(
        '${dir.path}/schedule.db',
      );
      final row = (await raw.query(
        'timetables',
        where: 'id = ?',
        whereArgs: ['second'],
      )).single;
      final payload =
          jsonDecode(row['payload'] as String) as Map<String, dynamic>;
      (payload['tables']['occurrence_changes'] as List).single['origin_id'] =
          'other@2026-10-05';
      await raw.update(
        'timetables',
        {'payload': jsonEncode(payload)},
        where: 'id = ?',
        whereArgs: ['second'],
      );
      await expectLater(repo.switchTimetable('second'), throwsStateError);
      expect((await repo.loadState()).activeId, 'default');
      expect((await repo.load()).revision, before.revision);
      expect((await repo.load()).changes.single.originId, 'r@2026-10-05');
    },
  );

  test('creation and deletion SQL failures roll back catalog source and destination', () async {
    final before = await repo.load();
    final raw = await databaseFactoryFfi.openDatabase(
      '${dir.path}/schedule.db',
    );
    await raw.execute(
      "CREATE TRIGGER reject_activation BEFORE UPDATE ON active_timetable BEGIN SELECT RAISE(FAIL, 'activation rejected'); END",
    );
    await expectLater(
      repo.createTimetable('second', '副课表'),
      throwsA(isA<DatabaseException>()),
    );
    expect((await repo.loadState()).timetables.map((t) => t.id), ['default']);
    expect((await repo.load()).revision, before.revision);
    expect((await repo.load()).courses.single.fullName, '合成原课程');
    await raw.execute('DROP TRIGGER reject_activation');
    await repo.createTimetable('second', '副课表');
    final blankRevision = (await repo.load()).revision;
    await raw.execute(
      "CREATE TRIGGER reject_delete BEFORE DELETE ON timetables BEGIN SELECT RAISE(FAIL, 'delete rejected'); END",
    );
    await expectLater(
      repo.deleteTimetable('second'),
      throwsA(isA<DatabaseException>()),
    );
    final state = await repo.loadState();
    expect(state.activeId, 'second');
    expect(state.timetables.map((t) => t.id), ['default', 'second']);
    expect(state.snapshot.revision, blankRevision);
    expect(state.snapshot.term, isNull);
    await raw.execute('DROP TRIGGER reject_delete');
    await repo.deleteTimetable('second');
    expect((await repo.load()).courses.single.fullName, '合成原课程');
  });
}
