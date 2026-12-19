import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_store.dart';

void main() {
  setUpAll(sqfliteFfiInit);
  test('new material defaults are standard while explicit high survives', () {
    const p = LocalPreferences();
    expect(p.frostedGlass, true);
    expect(p.liquidGlass, true);
    expect(p.glassLevel, FrostedGlassLevel.medium);
    expect(p.liquidLevel, FrostedGlassLevel.medium);
    expect(p.gaussianQuality, GaussianQuality.standard);
    final old = const LocalPreferences(gaussianQuality: GaussianQuality.high)
        .toJson();
    expect(
      LocalPreferences.fromJson(old).gaussianQuality,
      GaussianQuality.high,
    );
    old.remove('gaussianQuality');
    expect(
      LocalPreferences.fromJson(old).gaussianQuality,
      GaussianQuality.standard,
    );
  });
  test(
    'local preferences survive reopening without changing timetable revisions',
    () async {
      final folder = Directory.systemTemp.createTempSync('local_preferences_');
      final dbPath = path.join(folder.path, 'schedule.db');
      Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
        path: dbPath,
        factory: databaseFactoryFfi,
      );
      final repo = await open();
      expect((await repo.loadPreferences()).nickname, '');
      expect(
        await repo.save(
          ScheduleSnapshot(
            term: TeachingTerm(
              id: 't',
              firstMonday: CalendarDate(2026, 9, 28),
              totalWeeks: 20,
            ),
          ),
        ),
        1,
      );
      await repo.savePreferences(
        const LocalPreferences(
          nickname: '合成昵称',
          avatar: 3,
          appearance: AppAppearance.dark,
          reduceMotion: true,
          frostedGlass: false,
          hapticFeedback: false,
          avatarPhoto: 'avatar-test.jpg',
        ),
      );
      expect((await repo.load()).revision, 1);
      await repo.save(await repo.load());
      await repo.close();
      final reopened = await open();
      final preferences = await reopened.loadPreferences();
      expect(preferences.nickname, '合成昵称');
      expect(preferences.avatar, 3);
      expect(preferences.appearance, AppAppearance.dark);
      expect(preferences.reduceMotion, true);
      expect(preferences.frostedGlass, false);
      expect(preferences.hapticFeedback, false);
      expect(preferences.avatarPhoto, 'avatar-test.jpg');
      expect((await reopened.load()).revision, 2);
      expect((await reopened.load()).term!.id, 't');
      await reopened.close();
      folder.deleteSync(recursive: true);
    },
  );

  test('failed preference write preserves old choices and malformed data is not silently erased', () async {
    final folder = Directory.systemTemp.createTempSync(
      'local_preferences_failure_',
    );
    final dbPath = path.join(folder.path, 'schedule.db');
    Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
      path: dbPath,
      factory: databaseFactoryFfi,
    );
    final repo = await open();
    await repo.savePreferences(const LocalPreferences(nickname: '保留的昵称'));
    await repo.close();
    final preferencePath = path.join(folder.path, 'ruqiclass_preferences.db');
    final raw = await databaseFactoryFfi.openDatabase(preferencePath);
    await raw.execute(
      "CREATE TRIGGER reject_edit BEFORE INSERT ON preferences BEGIN SELECT RAISE(FAIL, 'test write rejected'); END",
    );
    await raw.close();
    final reopened = await open();
    await expectLater(
      reopened.savePreferences(const LocalPreferences(nickname: '不得覆盖')),
      throwsA(isA<DatabaseException>()),
    );
    expect((await reopened.loadPreferences()).nickname, '保留的昵称');
    expect((await reopened.load()).revision, 0);
    await reopened.close();
    final corrupted = await databaseFactoryFfi.openDatabase(preferencePath);
    await corrupted.update('preferences', {
      'value': 'invalid-json',
    }, where: 'id = 1');
    await corrupted.close();
    final last = await open();
    await expectLater(last.loadPreferences(), throwsA(isA<FormatException>()));
    expect((await last.load()).term, isNull);
    await last.close();
    final store = P2Store(openRepository: open);
    await store.load();
    expect(store.loadError, isNull);
    expect(store.snapshot, isNotNull);
    expect(store.preferencesError, isA<FormatException>());
    final courseSnapshot = store.snapshot;
    await store.retryPreferences();
    expect(identical(store.snapshot, courseSnapshot), true);
    await expectLater(
      store.savePreferences(const LocalPreferences()),
      throwsA(isA<StateError>()),
    );
    store.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final preserved = await databaseFactoryFfi.openDatabase(preferencePath);
    expect(
      (await preserved.query('preferences')).single['value'],
      'invalid-json',
    );
    await preserved.close();
    folder.deleteSync(recursive: true);
  });
}
