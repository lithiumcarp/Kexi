import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/schedule_editing.dart';

import 'multiple_timetables_test.dart' show multiSample;

ScheduleSnapshot importedDraft(ScheduleSnapshot current) => ScheduleSnapshot(
  term: current.term ?? multiSample().term,
  periods: current.periods.isEmpty ? multiSample().periods : current.periods,
  courses: [
    ...current.courses,
    Course(id: 'imported', fullName: '导入课程'),
  ],
  rules: [
    ...current.rules,
    MeetingRule(
      id: 'imported-rule',
      courseId: 'imported',
      weekday: 2,
      slotId: 'slot',
      weeks: WeekPattern.range(1, 10),
    ),
  ],
  changes: current.changes,
  additions: current.additions,
  revision: current.revision,
);

void main() {
  setUpAll(sqfliteFfiInit);
  late Directory dir;
  late SqliteScheduleRepository repo;
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('smart_import_');
    repo = await SqliteScheduleRepository.open(
      path: '${dir.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
  });
  tearDown(() async {
    await repo.close();
    dir.deleteSync(recursive: true);
  });

  Future<void> commit(String id, {String? name}) async {
    final state = await repo.loadState();
    await repo.commitImport(
      id: id,
      targetId: state.activeId,
      expectedRevision: state.snapshot.revision,
      draft: importedDraft(state.snapshot),
      filename: '课程.csv',
      newTimetableName: name,
      provenance: {
        'rows': [
          {
            'sourceKey': 'row-1',
            'signature': 'abc',
            'ruleIds': ['imported-rule'],
            'additionIds': <String>[],
          },
        ],
      },
    );
  }

  test(
    'initial import persists blank before image and support data on reopen',
    () async {
      await commit('first');
      await repo.saveImportDraft('draft', {
        'filename': '课程.csv',
        'targetId': 'default',
      });
      await repo.saveImportRecipe('columns', {'name': 0, 'weeks': 3});
      final history = await repo.loadImportHistory('default');
      expect(history.single['filename'], '课程.csv');
      expect(
        jsonDecode(
          history.single['before_payload'] as String,
        )['tables']['terms'],
        isEmpty,
      );
      expect(
        jsonDecode(
          history.single['provenance'] as String,
        )['rows'].single['sourceKey'],
        'row-1',
      );
      expect(await repo.importSupportBytes(), greaterThan(0));
      await repo.close();
      repo = await SqliteScheduleRepository.open(
        path: '${dir.path}/schedule.db',
        factory: databaseFactoryFfi,
      );
      expect((await repo.load()).rules.single.id, 'imported-rule');
      expect((await repo.loadImportDrafts()).single['id'], 'draft');
      expect((await repo.loadImportRecipes())['columns']!['weeks'], 3);
      await repo.deleteImportDraft('draft');
      expect(await repo.loadImportDrafts(), isEmpty);
      await repo.clearImportSupport();
      expect(await repo.loadImportRecipes(), isEmpty);
      expect(await repo.loadImportHistory('default'), hasLength(1));
      expect((await repo.previewImportUndo('first'))['canUndo'], true);
      await repo.undoImport(
        'first',
        expectedRevision: (await repo.load()).revision,
      );
      expect((await repo.load()).term, isNull);
      await repo.clearImportSupport(history: true);
      expect(await repo.importSupportBytes(), 0);
    },
  );

  test('new timetable import saves and switches atomically without changing origin', () async {
    await repo.save(multiSample());
    final before = await repo.load();
    await commit('new', name: '新学期');
    final state = await repo.loadState();
    expect(state.activeId, isNot('default'));
    expect(state.snapshot.revision, before.revision + 1);
    expect(state.timetables, hasLength(2));
    expect(
      (await repo.loadImportHistory(state.activeId)).single['timetable_id'],
      state.activeId,
    );
    await repo.switchTimetable('default');
    expect((await repo.load()).courses.single.fullName, '合成原课程');
    await expectLater(
      commit('duplicate-name', name: '新学期'),
      throwsArgumentError,
    );
    expect((await repo.loadState()).timetables, hasLength(2));
  });

  test('failed history insert rolls back schedule, new catalog, active id and revision', () async {
    await repo.save(multiSample());
    final before = await repo.load();
    final raw = await databaseFactoryFfi.openDatabase(
      '${dir.path}/schedule.db',
    );
    await raw.execute(
      "CREATE TRIGGER reject_import BEFORE INSERT ON import_batches BEGIN SELECT RAISE(FAIL, 'history failed'); END",
    );
    await expectLater(
      commit('fail', name: '不得留下半份'),
      throwsA(isA<DatabaseException>()),
    );
    final state = await repo.loadState();
    expect(state.activeId, 'default');
    expect(state.timetables, hasLength(1));
    expect(state.snapshot.revision, before.revision);
    expect(state.snapshot.courses.single.id, 'c');
    expect(await repo.loadImportHistory('default'), isEmpty);
  });

  test(
    'target, revision and reused batch guard prevent stale replay',
    () async {
      await repo.save(multiSample());
      final before = await repo.load();
      final draft = importedDraft(before);
      await commit('once');
      await expectLater(
        repo.commitImport(
          id: 'once',
          targetId: 'default',
          expectedRevision: before.revision,
          draft: draft,
          filename: '课程.csv',
        ),
        throwsA(anything),
      );
      await expectLater(
        repo.commitImport(
          id: 'stale',
          targetId: 'default',
          expectedRevision: before.revision,
          draft: draft,
          filename: '课程.csv',
        ),
        throwsA(isA<StaleScheduleRevision>()),
      );
      final now = await repo.load();
      await expectLater(
        repo.commitImport(
          id: 'target',
          targetId: 'missing',
          expectedRevision: now.revision,
          draft: now,
          filename: '课程.csv',
        ),
        throwsStateError,
      );
      expect(await repo.loadImportHistory('default'), hasLength(1));
      expect((await repo.load()).revision, now.revision);
    },
  );

  test(
    'undo reverses imported entities while preserving disjoint later edits',
    () async {
      await repo.save(multiSample());
      await commit('undo');
      final current = await repo.load();
      await repo.save(
        ScheduleEditing.updateCourse(
          current,
          Course(id: 'c', fullName: '后续修改', colorValue: 123),
        ),
      );
      final edited = await repo.load();
      await repo.save(
        ScheduleSnapshot(
          term: edited.term,
          periods: edited.periods,
          courses: [
            ...edited.courses,
            Course(id: 'later', fullName: '后续新增'),
          ],
          rules: edited.rules,
          changes: edited.changes,
          additions: edited.additions,
          revision: edited.revision,
        ),
      );
      expect((await repo.previewImportUndo('undo'))['canUndo'], true);
      final result = await repo.undoImport(
        'undo',
        expectedRevision: (await repo.load()).revision,
      );
      expect(
        result.snapshot.courses.map((c) => c.id),
        containsAll(['c', 'later']),
      );
      expect(result.snapshot.courses.any((c) => c.id == 'imported'), false);
      expect(
        result.snapshot.courses.firstWhere((c) => c.id == 'c').fullName,
        '后续修改',
      );
      expect(result.snapshot.changes, hasLength(1));
      expect(result.snapshot.additions, hasLength(1));
      expect((await repo.previewImportUndo('undo'))['canUndo'], false);
      await expectLater(
        repo.undoImport('undo', expectedRevision: result.snapshot.revision),
        throwsStateError,
      );
    },
  );

  test('undo blocks edits to imported course and later dependencies', () async {
    await repo.save(multiSample());
    await commit('blocked');
    await repo.save(
      ScheduleEditing.updateCourse(
        await repo.load(),
        Course(id: 'imported', fullName: '手动编辑导入课'),
      ),
    );
    final preview = await repo.previewImportUndo('blocked');
    expect(preview['canUndo'], false);
    expect(preview['conflicts'], isNotEmpty);
    final revision = (await repo.load()).revision;
    await expectLater(
      repo.undoImport('blocked', expectedRevision: revision),
      throwsStateError,
    );
    expect((await repo.load()).revision, revision);
    await repo.save(
      ScheduleEditing.updateCourse(
        await repo.load(),
        Course(id: 'imported', fullName: '导入课程'),
      ),
    );
    final current = await repo.load();
    await repo.save(
      ScheduleSnapshot(
        term: current.term,
        periods: current.periods,
        courses: current.courses,
        rules: [
          ...current.rules,
          MeetingRule(
            id: 'later-rule',
            courseId: 'imported',
            weekday: 3,
            slotId: 'slot',
            weeks: WeekPattern.range(1, 10),
          ),
        ],
        changes: current.changes,
        additions: current.additions,
        revision: current.revision,
      ),
    );
    expect((await repo.previewImportUndo('blocked'))['canUndo'], false);
  });

  test(
    'undo revision and timetable switch guards leave batch available',
    () async {
      await repo.save(multiSample());
      await commit('guarded');
      final revision = (await repo.load()).revision;
      await expectLater(
        repo.undoImport('guarded', expectedRevision: revision - 1),
        throwsA(isA<StaleScheduleRevision>()),
      );
      await repo.createTimetable('other', '其他课表');
      expect((await repo.previewImportUndo('guarded'))['canUndo'], false);
      await expectLater(
        repo.undoImport(
          'guarded',
          expectedRevision: (await repo.load()).revision,
        ),
        throwsStateError,
      );
      await repo.switchTimetable('default');
      expect((await repo.previewImportUndo('guarded'))['canUndo'], true);
    },
  );

  test('undo restores imported updates and deletions without replaying unrelated rows', () async {
    await repo.save(multiSample());
    final before = await repo.load();
    await repo.commitImport(
      id: 'updates',
      targetId: 'default',
      expectedRevision: before.revision,
      filename: '更新.csv',
      draft: ScheduleSnapshot(
        term: before.term,
        periods: before.periods,
        courses: [
          Course(
            id: 'c',
            fullName: '导入修改',
            teacher: '新教师',
            colorValue: before.courses.single.colorValue,
          ),
        ],
        rules: before.rules,
        additions: before.additions,
        revision: before.revision,
      ),
    );
    final current = await repo.load();
    await repo.save(
      ScheduleSnapshot(
        term: current.term,
        periods: current.periods,
        courses: [
          ...current.courses,
          Course(id: 'later', fullName: '之后新增'),
        ],
        rules: current.rules,
        additions: current.additions,
        revision: current.revision,
      ),
    );
    final state = await repo.undoImport(
      'updates',
      expectedRevision: (await repo.load()).revision,
    );
    expect(
      state.snapshot.courses.firstWhere((c) => c.id == 'c').fullName,
      '合成原课程',
    );
    expect(
      state.snapshot.courses.firstWhere((c) => c.id == 'c').colorValue,
      0xFFE6F0FF,
    );
    expect(state.snapshot.courses.any((c) => c.id == 'later'), true);
    expect(
      state.snapshot.changes.single.originId,
      before.changes.single.originId,
    );
  });

  test(
    'failed undo marker rolls back inverse schedule and leaves batch undoable',
    () async {
      await repo.save(multiSample());
      await commit('undo-failure');
      final revision = (await repo.load()).revision;
      final raw = await databaseFactoryFfi.openDatabase(
        '${dir.path}/schedule.db',
      );
      await raw.execute(
        "CREATE TRIGGER reject_undo BEFORE UPDATE ON import_batches BEGIN SELECT RAISE(FAIL, 'undo marker failed'); END",
      );
      await expectLater(
        repo.undoImport('undo-failure', expectedRevision: revision),
        throwsA(isA<DatabaseException>()),
      );
      expect((await repo.load()).revision, revision);
      expect((await repo.load()).courses.any((c) => c.id == 'imported'), true);
      expect((await repo.previewImportUndo('undo-failure'))['canUndo'], true);
    },
  );

  test(
    'support cleanup retains all active and archived schedule data',
    () async {
      await repo.save(multiSample());
      await commit('support', name: '导入副课表');
      final current = await repo.loadState();
      await repo.saveImportDraft('temp', {'stage': 'review'});
      await repo.saveImportRecipe('mapping', {'name': 0});
      await repo.clearImportSupport(history: true);
      expect(await repo.importSupportBytes(), 0);
      final after = await repo.loadState();
      expect(after.activeId, current.activeId);
      expect(after.snapshot.revision, current.snapshot.revision);
      expect(after.snapshot.courses, hasLength(2));
      expect(after.snapshot.additions.single.id, 'a');
      await repo.switchTimetable('default');
      expect((await repo.load()).courses.single.id, 'c');
    },
  );

  test(
    'malformed support JSON stays isolated and cleanup retains undo evidence',
    () async {
      await repo.save(multiSample());
      await commit('support-corrupt');
      await repo.saveImportDraft('draft', {'stage': 'review'});
      await repo.saveImportRecipe('recipe', {'name': 0});
      final raw = await databaseFactoryFfi.openDatabase(
        '${dir.path}/schedule.db',
      );
      await raw.update('import_drafts', {'value': '{broken'});
      await raw.update('import_recipes', {'value': '{broken'});
      await expectLater(repo.loadImportDrafts(), throwsFormatException);
      await expectLater(repo.loadImportRecipes(), throwsFormatException);
      expect((await repo.load()).courses, hasLength(2));
      final revision = (await repo.load()).revision;
      await repo.clearImportSupport();
      expect(await repo.loadImportDrafts(), isEmpty);
      expect(await repo.loadImportRecipes(), isEmpty);
      expect((await repo.load()).revision, revision);
      expect(await repo.loadImportHistory('default'), hasLength(1));
      expect(
        (await repo.previewImportUndo('support-corrupt'))['canUndo'],
        true,
      );
      await repo.undoImport('support-corrupt', expectedRevision: revision);
      expect((await repo.load()).courses.single.id, 'c');
    },
  );

  test('readTimetable reads active or archived data without switching or changing revision', () async {
    await repo.save(multiSample());
    await repo.createTimetable('blank', '空白课表');
    final before = await repo.loadState();
    final archived = await repo.readTimetable('default');
    expect(archived.periods.single.startMinute, 480);
    expect(archived.periods.single.endMinute, 525);
    expect(archived.courses.single.id, 'c');
    expect(archived.revision, before.snapshot.revision);
    final active = await repo.readTimetable('blank');
    expect(active.term, isNull);
    expect(active.courses, isEmpty);
    await expectLater(repo.readTimetable('missing'), throwsStateError);
    final after = await repo.loadState();
    expect(after.activeId, before.activeId);
    expect(after.snapshot.revision, before.snapshot.revision);
    expect(after.snapshot.term, isNull);
    expect(after.snapshot.periods, isEmpty);
  });

  test('v4 schema migration preserves active and archived schedules', () async {
    await repo.save(multiSample());
    await repo.createTimetable('copy', '保留副课表', copyCurrent: true);
    await repo.close();
    final raw = await databaseFactoryFfi.openDatabase(
      '${dir.path}/schedule.db',
    );
    for (final table in ['import_batches', 'import_drafts', 'import_recipes']) {
      await raw.execute('DROP TABLE $table');
    }
    await raw.setVersion(4);
    await raw.close();
    repo = await SqliteScheduleRepository.open(
      path: '${dir.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
    final state = await repo.loadState();
    expect(state.activeId, 'copy');
    expect(state.timetables, hasLength(2));
    expect(state.snapshot.changes, hasLength(1));
    await repo.switchTimetable('default');
    expect((await repo.load()).courses.single.id, 'c');
    await repo.saveImportDraft('migrated', {'format': 'csv'});
    expect(await repo.loadImportDrafts(), hasLength(1));
  });
}
