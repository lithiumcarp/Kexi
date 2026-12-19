import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/p2_store.dart';

import 'reminder_store_test.dart' show RecordingReminders;
import 'smart_import_persistence_test.dart' show importedDraft;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  test('store commits, guards, support wrappers and undo publish refreshed reminders', () async {
    final dir = Directory.systemTemp.createTempSync('smart_import_store_');
    final repo = await SqliteScheduleRepository.open(
      path: '${dir.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
    final native = RecordingReminders();
    final store = P2Store(openRepository: () async => repo, reminders: native);
    await store.load();
    final revision = store.snapshot!.revision;
    await store.commitImport(
      id: 'store',
      targetId: store.activeTimetableId,
      expectedRevision: revision,
      draft: importedDraft(store.snapshot!),
      filename: '课程.csv',
      newTimetableName: '导入课表',
    );
    expect(store.saving, false);
    expect(store.activeTimetableName, '导入课表');
    final activeId = store.activeTimetableId;
    final activeRevision = store.snapshot!.revision;
    expect((await store.readTimetable('default')).term, isNull);
    expect((await store.readTimetable(activeId)).courses.single.id, 'imported');
    expect(store.activeTimetableId, activeId);
    expect(store.snapshot!.revision, activeRevision);
    expect(store.snapshot!.courses.single.id, 'imported');
    expect(native.plans.last.toJson()['timetableId'], store.activeTimetableId);
    expect(
      await store.loadImportHistory(store.activeTimetableId),
      hasLength(1),
    );
    await store.saveImportDraft('draft', {'stage': 'review'});
    expect((await store.loadImportDrafts()).single['stage'], 'review');
    await store.saveImportRecipe('recipe', {
      'periods': [480, 525],
    });
    expect(await store.loadImportRecipes(), contains('recipe'));
    expect(await store.importSupportBytes(), greaterThan(0));
    await store.deleteImportDraft('draft');
    await store.clearImportSupport();
    expect(await store.loadImportDrafts(), isEmpty);
    expect((await store.previewImportUndo('store'))['canUndo'], true);
    await expectLater(
      store.undoImport('store', expectedRevision: revision),
      throwsA(isA<StaleScheduleRevision>()),
    );
    expect(store.saving, false);
    expect(store.snapshot!.courses, hasLength(1));
    final undo = await store.undoImport(
      'store',
      expectedRevision: store.snapshot!.revision,
    );
    expect(undo.snapshot.term, isNull);
    expect(store.snapshot!.term, isNull);
    expect(native.plans.last.events, isEmpty);
    store.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    dir.deleteSync(recursive: true);
  });
}
