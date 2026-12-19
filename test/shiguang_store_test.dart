import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/local_reminders.dart';
import 'package:ruqiclass_p0/p2_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  final now = DateTime(2026, 10, 5, 9);
  test(
    'committed manual quota survives store recreation and resets by local date',
    () async {
      var clock = DateTime(2026, 10, 5, 10);
      final folder = Directory.systemTemp.createTempSync('quote_daily_quota_');
      Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
        path: '${folder.path}/schedule.db',
        factory: databaseFactoryFfi,
      );
      var store = P2Store(openRepository: open, now: () => clock);
      await store.load();
      for (var i = 0; i < 10; i++) {
        await store.refreshQuote(manual: true);
      }
      expect(store.quoteManualRemaining, 0);
      final id = store.preferences.quoteId;
      await expectLater(store.refreshQuote(manual: true), throwsStateError);
      expect(store.preferences.quoteId, id);
      store.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      store = P2Store(openRepository: open, now: () => clock);
      await store.load();
      expect(store.quoteManualRemaining, 0);
      clock = DateTime(2026, 10, 6);
      expect(store.quoteManualRemaining, 10);
      await store.refreshQuote(manual: true);
      expect(store.quoteManualRemaining, 9);
      store.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      folder.deleteSync(recursive: true);
    },
  );
  test(
    'failed quote write preserves previous choice, course data and can retry',
    () async {
      final folder = Directory.systemTemp.createTempSync(
        'quote_write_failure_',
      );
      Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
        path: '${folder.path}/schedule.db',
        factory: databaseFactoryFfi,
      );
      final repo = await open();
      await repo.savePreferences(
        const LocalPreferences(
          nickname: '保留的昵称',
          quoteId: 'q001',
          quotePeriod: 'daily:2026-10-05',
          quoteHistory: ['q001'],
        ),
      );
      await repo.close();
      final raw = await databaseFactoryFfi.openDatabase(
        '${folder.path}/ruqiclass_preferences.db',
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await raw.execute(
        "CREATE TRIGGER reject_edit BEFORE INSERT ON preferences BEGIN SELECT RAISE(FAIL, 'test write rejected'); END",
      );
      final store = P2Store(openRepository: open, now: () => now);
      await store.load();
      expect(store.loadError, isNull);
      final original = store.preferences.toJson();
      final revision = store.snapshot!.revision;
      await expectLater(
        store.refreshQuote(manual: true),
        throwsA(isA<DatabaseException>()),
      );
      expect(store.preferences.toJson(), original);
      expect(store.quoteManualRemaining, 10);
      expect(store.quoteError, isA<DatabaseException>());
      expect(store.snapshot!.revision, revision);
      await raw.execute('DROP TRIGGER reject_edit');
      await raw.close();
      await store.refreshQuote(manual: true);
      expect(store.preferences.quoteId, isNot('q001'));
      expect(store.preferences.nickname, '保留的昵称');
      expect(store.quoteError, isNull);
      expect(store.quoteManualRemaining, 9);
      final selected = store.preferences.quoteId;
      store.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      final read = await open();
      expect((await read.loadPreferences()).quoteId, selected);
      expect((await read.load()).revision, revision);
      await read.close();
      folder.deleteSync(recursive: true);
    },
  );

  test('entry queued during preference save keeps latest settings and does not reschedule reminders', () async {
    var reminderWrites = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(LocalReminders.channel, (call) async {
          if (call.method == 'replace') reminderWrites++;
          return <String, Object>{'supported': true};
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(LocalReminders.channel, null),
    );
    final folder = Directory.systemTemp.createTempSync('quote_write_queue_');
    Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
      path: '${folder.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
    final repo = await open();
    await repo.savePreferences(
      const LocalPreferences(quoteCadence: QuoteCadence.appEntry),
    );
    await repo.close();
    final store = P2Store(openRepository: open, now: () => now);
    await store.load();
    final first = store.preferences.quoteId;
    final revision = store.snapshot!.revision;
    final pending = store.savePreferences(
      store.preferences.copyWith(
        nickname: '最新昵称',
        frostedGlass: false,
        glassLevel: FrostedGlassLevel.high,
      ),
    );
    expect(store.savingPreferences, true);
    await store.refreshQuote(appEntry: true);
    await pending;
    for (var i = 0; i < 30 && store.savingPreferences; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(store.savingPreferences, false);
    expect(store.preferences.quoteId, isNot(first));
    expect(store.preferences.nickname, '最新昵称');
    expect(store.preferences.frostedGlass, false);
    expect(store.preferences.glassLevel, FrostedGlassLevel.high);
    expect(store.snapshot!.revision, revision);
    expect(
      reminderWrites,
      2,
    ); // Load and settings save, none from the queued quote.
    await store.refreshQuote(manual: true);
    expect(reminderWrites, 2);
    store.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    folder.deleteSync(recursive: true);
  });
}
