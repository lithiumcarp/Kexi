import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/local_csv.dart';
import 'package:ruqiclass_p0/domain/csv_import.dart';
import 'package:ruqiclass_p0/p2_csv_import.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'csv_import_test.dart' show fixture;
import 'import_ui_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  Future<(P2Store, SqliteScheduleRepository)> setup(
    WidgetTester t, {
    String? initial,
  }) async {
    t.view.physicalSize = const Size(700, 2200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    late P2Store store;
    late SqliteScheduleRepository repo;
    await t.runAsync(() async {
      repo = await SqliteScheduleRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      await repo.save(fixture());
      store = P2Store(openRepository: () async => repo);
      await store.load();
      if (initial != null) {
        await store.apply(
          (s) => CsvImport.plan(s, CsvImport.read(initial), store.newId).draft,
        );
      }
    });
    addTearDown(store.dispose);
    return (store, repo);
  }

  void mock(String text) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          LocalCsv.channel,
          (c) async => c.method == 'pick'
              ? {'name': '示例.csv', 'encoding': 'UTF-8', 'text': text}
              : true,
        );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(LocalCsv.channel, null),
    );
  }

  Future<void> append(WidgetTester t) async {
    await revealImport(t, find.byKey(const Key('import-new-table')));
    if (t
        .widget<SwitchListTile>(find.byKey(const Key('import-new-table')))
        .value) {
      await t.tap(find.byKey(const Key('import-new-table')));
      await t.pumpAndSettle();
    }
  }

  testWidgets(
    'CSV preview corrects row and commits only after explicit confirmation',
    (t) async {
      final (store, repo) = await setup(t);
      mock('课程名称,星期,课时,教学周,教师,教室\n演示课程,周九,1,1-16,,\n');
      await t.pumpWidget(MaterialApp(home: P2CsvImportPage(store: store)));
      await t.pumpAndSettle();
      await pickImportFile(t);
      await append(t);
      expect(store.snapshot!.rules, isEmpty);
      await revealImport(t, find.byKey(const Key('csv-confirm')));
      expect(
        t.widget<FilledButton>(find.byKey(const Key('csv-confirm'))).onPressed,
        isNotNull,
      );
      await t.tap(find.byKey(const Key('csv-confirm')));
      await t.pumpAndSettle();
      expect(store.snapshot!.rules, isEmpty);
      await revealImport(t, find.byKey(const Key('csv-edit-0')));
      await t.tap(find.byKey(const Key('csv-edit-0')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('csv-row-weekday')), '周一');
      if (find.byKey(const Key('import-source-ack')).evaluate().isNotEmpty) {
        await revealImport(t, find.byKey(const Key('import-source-ack')));
        await t.tap(find.byKey(const Key('import-source-ack')));
        await t.pump();
      }
      await revealImport(t, find.byKey(const Key('csv-row-save')));
      await t.tap(find.byKey(const Key('csv-row-save')));
      await t.pumpAndSettle();
      expect(store.snapshot!.rules, isEmpty);
      await revealImport(t, find.byKey(const Key('csv-confirm')));
      expect(
        t.widget<FilledButton>(find.byKey(const Key('csv-confirm'))).onPressed,
        isNotNull,
      );
      await t.tap(find.byKey(const Key('csv-confirm')));
      await waitForImport(t);
      expect(store.snapshot!.rules, hasLength(1));
      expect(store.snapshot!.courses.single.fullName, '演示课程');
      final reopened = await t.runAsync(() => repo.load());
      expect(reopened!.rules.single.slotId, 'a');
    },
  );
  test('native CSV chooser cancellation is not an error', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(LocalCsv.channel, (c) async => null);
    expect(await const LocalCsv().pick(), isNull);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(LocalCsv.channel, null);
  });
  testWidgets(
    'changing selected import rows invalidates existing-course consent',
    (t) async {
      final (store, _) = await setup(
        t,
        initial: '课程名称,星期,课时,教学周,教师,教室\nA,1,1,1,,\nB,2,2,1,,\n',
      );
      mock('课程名称,星期,课时,教学周,教师,教室\nA,3,1,1,,\nB,4,2,1,,\n');
      await t.pumpWidget(MaterialApp(home: P2CsvImportPage(store: store)));
      await t.pumpAndSettle();
      await pickImportFile(t);
      await append(t);
      await revealImport(t, find.byKey(const Key('import-group-B')));
      await t.tap(find.byKey(const Key('import-group-B')));
      await t.pumpAndSettle();
      await revealImport(t, find.byKey(const Key('csv-include-1')));
      await t.tap(find.byKey(const Key('csv-include-1')));
      await t.pumpAndSettle();
      await revealImport(t, find.byKey(const Key('csv-reuse-confirm')));
      await t.tap(find.byKey(const Key('csv-reuse-confirm')));
      await t.pumpAndSettle();
      expect(find.text('确认导入1条安排'), findsOneWidget);
      await revealImport(t, find.byKey(const Key('csv-include-1')));
      await t.tap(find.byKey(const Key('csv-include-1')));
      await t.pumpAndSettle();
      await revealImport(t, find.byKey(const Key('csv-reuse-confirm')));
      expect(
        t
            .widget<CheckboxListTile>(
              find.byKey(const Key('csv-reuse-confirm')),
            )
            .value,
        false,
      );
      await revealImport(t, find.byKey(const Key('csv-confirm')));
      expect(
        t.widget<FilledButton>(find.byKey(const Key('csv-confirm'))).onPressed,
        isNotNull,
      );
      final revisionBefore = store.snapshot!.revision;
      await t.tap(find.byKey(const Key('csv-confirm')));
      await t.pumpAndSettle();
      expect(store.snapshot!.revision, revisionBefore);
      expect(
        find.byKey(const Key('csv-reuse-confirm')).hitTestable(),
        findsOneWidget,
      );
      await flushImportDraft(t);
    },
  );
}
