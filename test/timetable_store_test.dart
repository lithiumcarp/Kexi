import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/schedule_editing.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:ruqiclass_p0/local_preferences.dart';

import 'reminder_store_test.dart' show RecordingReminders;
import 'multiple_timetables_test.dart' show multiSample;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  test('store publishes isolated active identity and reminders; shared preferences survive', () async {
    final dir = Directory.systemTemp.createTempSync('timetable_store_');
    final repo = await SqliteScheduleRepository.open(
      path: '${dir.path}/ruqiclass.db',
      factory: databaseFactoryFfi,
    );
    await repo.save(multiSample());
    final native = RecordingReminders();
    final store = P2Store(openRepository: () async => repo, reminders: native);
    await store.load();
    await store.savePreferences(
      store.preferences.copyWith(
        nickname: '合成用户',
        appearance: AppAppearance.dark,
      ),
    );
    expect(store.activeTimetableId, 'default');
    await store.createTimetable('合成副课表', copyCurrent: true);
    final secondId = store.activeTimetableId;
    expect(native.plans.last.toJson()['timetableId'], secondId);
    await store.apply(
      (s) =>
          ScheduleEditing.updateCourse(s, Course(id: 'c', fullName: '仅副课表课程')),
    );
    await store.switchTimetable('default');
    expect(store.snapshot!.courses.single.fullName, '合成原课程');
    expect(native.plans.last.toJson()['timetableId'], 'default');
    expect(store.preferences.nickname, '合成用户');
    expect(store.preferences.appearance, AppAppearance.dark);
    await store.createTimetable('空白课表');
    expect(store.snapshot!.term, isNull);
    final blankId = store.activeTimetableId;
    final oldRevision = store.snapshot!.revision;
    await store.apply(
      (s) => ScheduleEditing.initialize(
        term: multiSample().term!,
        periods: multiSample().periods,
        revision: s.revision,
      ),
    );
    expect(store.snapshot!.revision, oldRevision + 1);
    expect(store.snapshot!.courses, isEmpty);
    await store.deleteTimetable(blankId);
    expect(store.activeTimetableId, 'default');
    expect(native.plans.last.toJson()['timetableId'], 'default');
    await store.switchTimetable(secondId);
    final revision = store.snapshot!.revision;
    await expectLater(store.switchTimetable('missing'), throwsStateError);
    expect(store.snapshot!.revision, revision);
    expect(store.activeTimetableId, secondId);
    expect(store.saving, false);
    store.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final reopened = await SqliteScheduleRepository.open(
      path: '${dir.path}/ruqiclass.db',
      factory: databaseFactoryFfi,
    );
    final state = await reopened.loadState();
    expect(state.activeId, secondId);
    expect(state.snapshot.courses.single.fullName, '仅副课表课程');
    await reopened.close();
    dir.deleteSync(recursive: true);
  });
}
