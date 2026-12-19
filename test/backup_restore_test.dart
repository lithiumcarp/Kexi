import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ruqiclass_p0/r11/settings_tab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/csv_backup.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/local_csv.dart';
import 'package:ruqiclass_p0/p2_backup.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';

import 'import_ui_helpers.dart';

import 'package:ruqiclass_p0/p2_csv_import.dart';

import 'csv_backup_test.dart' show backupFixture;
import 'current_week_test.dart' show openWeek;

Future<void> waitRestore(WidgetTester t, P2Store s) async {
  for (var i = 0; i < 60; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await t.pump(const Duration(milliseconds: 50));
    if (!s.saving && find.text('打开').evaluate().isNotEmpty) {
      await t.pumpAndSettle();
      return;
    }
  }
  throw TestFailure('Restore did not finish');
}

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets('restoring an ended shorter term opens its last valid week', (
    tester,
  ) async {
    await openWeek(
      tester,
      TeachingTerm(
        id: 'long-term',
        firstMonday: CalendarDate(2026, 10, 5),
        totalWeeks: 20,
      ),
      now: () => DateTime(2026, 11, 10, 9),
    );
    expect(find.textContaining('第 6 / 20 教学周'), findsOneWidget);
    await tester.tap(find.byKey(const Key('p2-nav-3')));
    await tester.pumpAndSettle();
    final store = tester.widget<R11SettingsContent>(find.byType(R11SettingsContent)).store;
    await tester.runAsync(
      () => store.apply(
        (current) => CsvBackup.forRestore(
          CsvBackup.decode(CsvBackup.encode(backupFixture())),
          current,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('p2-nav-1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('第 4 / 4 教学周'), findsOneWidget);
    expect(store.snapshot!.changes.length, 2);
    expect(tester.takeException(), isNull);
  });
  test(
    'SQL failure after deleting old rows rolls back the entire restore',
    () async {
      final folder = Directory.systemTemp.createTempSync('backup_restore_');
      final file = '${folder.path}/schedule.db';
      final repo = await SqliteScheduleRepository.open(
        path: file,
        factory: databaseFactoryFfi,
      );
      try {
        final source = backupFixture();
        await repo.save(CsvBackup.forRestore(source, await repo.load()));
        final before = await repo.load();
        final db = await databaseFactoryFfi.openDatabase(file);
        await db.execute(
          "CREATE TRIGGER fail_restore BEFORE INSERT ON courses BEGIN SELECT RAISE(ABORT,'synthetic restore failure'); END",
        );
        await expectLater(
          repo.save(
            CsvBackup.forRestore(
              CsvBackup.decode(CsvBackup.encode(source)),
              before,
            ),
          ),
          throwsA(isA<DatabaseException>()),
        );
        final after = await repo.load();
        expect(after.revision, before.revision);
        expect(CsvBackup.encode(after), CsvBackup.encode(before));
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
  testWidgets(
    'backup export and unified picker handle cancellation corruption stale preview and explicit replacement safely',
    (tester) async {
      tester.view.physicalSize = const Size(700, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late P2Store store;
      await tester.runAsync(() async {
        final repo = await SqliteScheduleRepository.open(
          path: inMemoryDatabasePath,
          factory: databaseFactoryFfi,
        );
        await repo.save(
          ScheduleSnapshot(
            term: backupFixture().term,
            courses: [Course(id: 'original', fullName: '原课表课程')],
          ),
        );
        store = P2Store(openRepository: () async => repo);
        await store.load();
      });
      addTearDown(store.dispose);
      String? selected;
      String? exported;
      bool pickerError = false;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        LocalCsv.channel,
        (call) async {
          if (call.method == 'export') {
            exported = (call.arguments as Map)['text'] as String;
            return true;
          }
          if (pickerError) {
            throw PlatformException(code: 'read', message: '无法读取文件');
          }
          return selected == null
              ? null
              : {'name': '备份.csv', 'text': selected, 'encoding': 'UTF-8'};
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          LocalCsv.channel,
          null,
        ),
      );
      await tester.pumpWidget(MaterialApp(home: P2BackupPage(store: store)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('backup-export')));
      await tester.pumpAndSettle();
      expect(CsvBackup.decode(exported!).courses.single.id, 'original');
      await tester.tap(find.byKey(const Key('backup-pick')));
      await tester.pumpAndSettle();
      expect(find.byType(P2CsvImportPage), findsOneWidget);
      await pickImportFile(tester);
      expect(store.snapshot!.courses.single.id, 'original');
      expect(find.byKey(const Key('csv-confirm')), findsNothing);
      pickerError = true;
      await pickImportFile(tester);
      expect(store.snapshot!.courses.single.id, 'original');
      pickerError = false;
      selected = CsvBackup.encode(backupFixture()).replaceFirst('校验值', '错误字段');
      await pickImportFile(tester);
      expect(store.snapshot!.courses.single.id, 'original');
      expect(find.text('已识别为课汐完整备份'), findsNothing);
      selected = CsvBackup.encode(backupFixture());
      await pickImportFile(tester);
      await revealImport(tester, find.byKey(const Key('import-new-table')));
      await tester.tap(find.byKey(const Key('import-new-table')));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => store.apply(
          (s) => ScheduleSnapshot(
            term: s.term,
            courses: s.courses,
            revision: s.revision,
          ),
        ),
      );
      await revealImport(tester, find.byKey(const Key('csv-confirm')));
      await tester.tap(find.byKey(const Key('csv-confirm')));
      await tester.pumpAndSettle();
      expect(store.snapshot!.courses.single.id, 'original');
      await revealImport(tester, find.text('刷新并重新核对'));
      await tester.tap(find.text('刷新并重新核对'));
      await tester.pumpAndSettle();
      await revealImport(tester, find.byKey(const Key('import-new-table')));
      await tester.tap(find.byKey(const Key('import-new-table')));
      await tester.pumpAndSettle();
      await revealImport(tester, find.byKey(const Key('csv-confirm')));
      await tester.tap(find.byKey(const Key('csv-confirm')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(store.snapshot!.courses.single.id, 'original');
      await tester.tap(find.byKey(const Key('csv-confirm')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认'));
      await waitForImport(tester);
      expect(store.snapshot!.courses.single.id, 'c');
      expect(store.snapshot!.changes, hasLength(2));
      expect(store.snapshot!.additions.single.id, 'extra');
    },
  );
}
