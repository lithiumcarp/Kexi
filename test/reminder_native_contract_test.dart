import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  test('native source query accepts the actual current Flutter SQLite schema and still rejects stale or other timetables', () async {
    final dir = await Directory.systemTemp.createTemp('native_contract_');
    final java =
        Platform.environment['JAVA_HOME'] ??
        r'C:\Program Files\Eclipse Adoptium\jdk-17.0.20.8-hotspot';
    final native = 'android/app/src/main/java/app/ruqiclass/carp';
    final exe = Platform.isWindows ? '.exe' : '';
    final compile = await Process.run('$java/bin/javac$exe', [
      '-d',
      dir.path,
      '$native/ReminderSourceGuard.java',
      'android/reminder-tests/ReminderSourceProbe.java',
    ]);
    expect(compile.exitCode, 0, reason: '${compile.stderr}');
    Future<ProcessResult> probe(List<String> args) => Process.run(
      '$java/bin/java$exe',
      ['-cp', dir.path, 'app.ruqiclass.carp.ReminderSourceProbe', ...args],
    );
    final repo = await SqliteScheduleRepository.open(
      path: '${dir.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
    try {
      await repo.save(ScheduleSnapshot());
      final state = await repo.loadState();
      final raw = await databaseFactoryFfi.openDatabase(
        '${dir.path}/schedule.db',
      );
      final schema =
          (await raw.rawQuery('PRAGMA user_version')).single.values.single
              as int;
      expect(schema, SqliteScheduleRepository.schemaVersion);
      final query = await probe(['query', '$schema']);
      expect(
        query.exitCode,
        0,
        reason:
            'Native source guard must accept the database produced by this app: ${query.stderr}',
      );
      final rows = await raw.rawQuery((query.stdout as String).trim());
      final actualId = rows.single['timetable_id'] as String;
      final revision = rows.single['revision'] as int;
      Future<String> matches(int expected, String id) async => (await probe([
        'match',
        '$schema',
        '$revision',
        actualId,
        '$expected',
        id,
      ])).stdout.toString().trim();
      expect(await matches(state.snapshot.revision, state.activeId), 'true');
      expect(await matches(revision + 1, state.activeId), 'false');
      expect(await matches(revision, 'other-timetable'), 'false');
      expect((await probe(['query', '${schema + 1}'])).exitCode, isNot(0));
    } finally {
      await repo.close();
      await dir.delete(recursive: true);
    }
  });
}
