import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/schedule_editing.dart';

import 'ai_agent_actions_test.dart' show agentSample;

void main() {
  setUpAll(sqfliteFfiInit);
  late Directory dir;
  late SqliteScheduleRepository repo;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('agent250_');
    repo = await SqliteScheduleRepository.open(
      path: '${dir.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
    await repo.save(agentSample());
  });
  tearDown(() async {
    await repo.close();
    await dir.delete(recursive: true);
  });
  Future<int> apply(String id, {String room = 'A502'}) async {
    final current = await repo.load();
    return repo.saveAgent(
      ScheduleEditing.updateCourse(
        current,
        Course(id: 'c1', fullName: '高数', room: room),
      ),
      timetableId: 'default',
      actionId: id,
      request: 'room:$room',
      items: [
        {'title': '教室', 'before': 'A101', 'after': room},
      ],
    );
  }

  test(
    'commit and journal are durable, duplicate id does not apply again',
    () async {
      await apply('a');
      final rev = (await repo.load()).revision;
      expect(await apply('a'), rev);
      expect((await repo.agentHistory('default')).length, 1);
      await repo.close();
      repo = await SqliteScheduleRepository.open(
        path: '${dir.path}/schedule.db',
        factory: databaseFactoryFfi,
      );
      expect((await repo.agentRecord('a'))!['after_revision'], rev);
      expect((await repo.load()).courses.single.room, 'A502');
      await expectLater(apply('a', room: 'B999'), throwsA(anything));
    },
  );
  test(
    'undo restores full prior data and rejects later manual edits',
    () async {
      await apply('a');
      final current = await repo.load();
      final undo = await repo.agentUndoDraft('a', 'default', current.revision);
      await repo.saveAgent(
        undo,
        timetableId: 'default',
        actionId: 'undo-a',
        request: 'undo:a',
        items: [
          {'title': '撤销', 'before': 'A502', 'after': 'A101'},
        ],
        undoId: 'a',
      );
      expect((await repo.load()).courses.single.room, 'A101');
      expect((await repo.load()).courses.single.teacher, '张老师');
      expect((await repo.agentRecord('a'))!['undone_revision'], isNotNull);
      await apply('b');
      await repo.save(
        ScheduleEditing.updateCourse(
          await repo.load(),
          Course(id: 'c1', fullName: '手动修改'),
        ),
      );
      await expectLater(
        repo.agentUndoDraft('b', 'default', (await repo.load()).revision),
        throwsA(anything),
      );
    },
  );
  test('journal failure rolls schedule and revision back', () async {
    final raw = await databaseFactoryFfi.openDatabase(
      '${dir.path}/schedule.db',
    );
    await raw.execute(
      "CREATE TRIGGER reject_agent BEFORE INSERT ON ai_schedule_actions BEGIN SELECT RAISE(FAIL,'journal rejected'); END",
    );
    final before = await repo.load();
    await expectLater(apply('fail'), throwsA(isA<DatabaseException>()));
    expect((await repo.load()).revision, before.revision);
    expect((await repo.load()).courses.single.room, 'A101');
    expect(await repo.agentRecord('fail'), isNull);
    await raw.execute('DROP TRIGGER reject_agent');
  });
  test('stale preview and different active timetable cannot write', () async {
    final stale = await repo.load();
    await apply('new');
    await expectLater(
      repo.saveAgent(
        stale,
        timetableId: 'default',
        actionId: 'old',
        request: 'old',
        items: [],
      ),
      throwsA(isA<StaleScheduleRevision>()),
    );
    await repo.createTimetable('other', '其他课表', copyCurrent: true);
    await expectLater(
      repo.saveAgent(
        await repo.load(),
        timetableId: 'default',
        actionId: 'wrong',
        request: 'wrong',
        items: [],
      ),
      throwsA(anything),
    );
  });
  test('version-three schedule upgrades preserving all course data', () async {
    final before = await repo.load();
    await repo.close();
    final old = await databaseFactoryFfi.openDatabase(
      '${dir.path}/schedule.db',
    );
    for (final table in ['import_batches', 'import_drafts', 'import_recipes']) {
      await old.execute('DROP TABLE $table');
    }
    await old.execute('DROP TABLE ai_schedule_actions');
    await old.execute('PRAGMA user_version = 3');
    await old.close();
    repo = await SqliteScheduleRepository.open(
      path: '${dir.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
    expect((await repo.load()).revision, before.revision);
    expect((await repo.load()).courses.single.room, 'A101');
    await apply('migrated');
    expect((await repo.agentHistory('default')).length, 1);
  });
  test('cancellation during transaction rolls every write back', () async {
    final current = await repo.load();
    var checks = 0;
    await expectLater(
      repo.saveAgent(
        ScheduleEditing.updateCourse(
          current,
          Course(id: 'c1', fullName: '高数', room: 'A502'),
        ),
        timetableId: 'default',
        actionId: 'cancel',
        request: 'cancel',
        items: [],
        beforeWrite: () {
          if (++checks == 2) throw StateError('cancelled');
        },
      ),
      throwsStateError,
    );
    expect((await repo.load()).revision, current.revision);
    expect((await repo.load()).courses.single.room, 'A101');
    expect(await repo.agentRecord('cancel'), isNull);
  });
}
