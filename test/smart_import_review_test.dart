import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/csv_backup.dart';
import 'package:ruqiclass_p0/domain/csv_import.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/importing/import_document.dart';
import 'package:ruqiclass_p0/p2_csv_import.dart';
import 'package:ruqiclass_p0/p2_import_editors.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'csv_backup_test.dart' show backupFixture;
import 'import_ui_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  Future<P2Store> setup(WidgetTester t) async {
    late P2Store store;
    await t.runAsync(() async {
      final repo = await SqliteScheduleRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      store = P2Store(openRepository: () async => repo);
      await store.load();
    });
    addTearDown(store.dispose);
    t.view.physicalSize = const Size(700, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    return store;
  }

  const a = SmartImportRequest(
    name: 'a.csv',
    text: '课程名称,星期,课时,教学周\n数学,1,1,1-16\n',
  );
  const b = SmartImportRequest(
    name: 'b.csv',
    text: '课程名称,星期,课时,教学周\n英语,2,2,1-16\n',
  );
  testWidgets('cancelled old recognition cannot overwrite a newer document', (
    t,
  ) async {
    final store = await setup(t);
    final lateResult = Completer<SmartImportDocument>();
    await t.pumpWidget(
      MaterialApp(
        home: P2CsvImportPage(
          store: store,
          decoder: (r) => r.name == 'a.csv'
              ? lateResult.future
              : Future.value(parseSmartImport(r)),
        ),
      ),
    );
    await t.pumpAndSettle();
    final dynamic state = t.state(find.byType(P2CsvImportPage));
    unawaited(state.reparse(a) as Future<void>);
    await t.pump();
    state.cancelRecognition();
    unawaited(state.reparse(b) as Future<void>);
    await waitForImport(t);
    expect(state.document.name, 'b.csv');
    lateResult.complete(parseSmartImport(a));
    await t.pump();
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await t.pump();
    expect(state.document.name, 'b.csv');
    expect(state.rows.single.course.name, '英语');
    expect(state.busy, false);
  });
  testWidgets(
    'returning from history preserves confirmed import configuration',
    (t) async {
      final store = await setup(t);
      await t.pumpWidget(MaterialApp(home: P2CsvImportPage(store: store)));
      await t.pumpAndSettle();
      final dynamic state = t.state(find.byType(P2CsvImportPage));
      unawaited(state.reparse(b) as Future<void>);
      await waitForImport(t);
      state.changed(() {
        state.monday = CalendarDate(2026, 9, 7);
        state.weeks.text = '23';
        state.name.text = '手动确认的课表';
        state.newTable = true;
      });
      await t.runAsync(() => state.returnedFromHistory() as Future<void>);
      await t.pump();
      expect(state.monday, CalendarDate(2026, 9, 7));
      expect(state.weeks.text, '23');
      expect(state.name.text, '手动确认的课表');
      expect(state.newTable, true);
    },
  );
  testWidgets(
    'structural source error requires explicit scope acknowledgement before repair',
    (t) async {
      await setup(t);
      SmartImportRow? result;
      final row = SmartImportRow(
        course: const CsvCourseRow(
          line: 2,
          name: '数学',
          weekday: '',
          periods: '',
          weeks: '',
        ),
        date: CalendarDate(2026, 10, 20),
        startMinute: 480,
        endMinute: 540,
        issues: const ['重复规则没有明确的结束条件'],
        raw: 'RRULE:FREQ=WEEKLY',
      );
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: FilledButton(
                onPressed: () async {
                  result = await Navigator.push<SmartImportRow>(
                    ctx,
                    MaterialPageRoute(
                      builder: (_) => P2ImportRowEditor(
                        row: row,
                        schedule: ScheduleSnapshot(),
                      ),
                    ),
                  );
                },
                child: const Text('编辑'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('编辑'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const Key('csv-row-save')));
      await t.tap(find.byKey(const Key('csv-row-save')));
      await t.pumpAndSettle();
      expect(result, isNull);
      expect(find.textContaining('原始内容存在未完整识别'), findsOneWidget);
      await t.ensureVisible(find.byKey(const Key('import-source-ack')));
      await t.tap(find.byKey(const Key('import-source-ack')));
      await t.pump();
      await t.ensureVisible(find.byKey(const Key('csv-row-save')));
      await t.tap(find.byKey(const Key('csv-row-save')));
      await t.pumpAndSettle();
      expect(result, isNotNull);
      expect(result!.date, CalendarDate(2026, 10, 20));
    },
  );
  testWidgets(
    'unified backup import preserves original timetable and records one committed batch',
    (t) async {
      final store = await setup(t);
      await t.runAsync(
        () => store.apply(
          (s) => ScheduleSnapshot(
            term: TeachingTerm(
              id: 'old',
              firstMonday: CalendarDate(2026, 9, 7),
              totalWeeks: 20,
            ),
            courses: [Course(id: 'original', fullName: '原有课程')],
            revision: s.revision,
          ),
        ),
      );
      final originalId = store.activeTimetableId;
      await t.pumpWidget(MaterialApp(home: P2CsvImportPage(store: store)));
      await t.pumpAndSettle();
      final dynamic state = t.state(find.byType(P2CsvImportPage));
      unawaited(
        state.reparse(
          SmartImportRequest(
            name: '完整备份.csv',
            text: CsvBackup.encode(backupFixture()),
          ),
        ) as Future<void>,
      );
      await waitForImport(t);
      expect(find.text('已识别为课汐完整备份'), findsOneWidget);
      expect(find.byKey(const Key('import-calendar')), findsNothing);
      expect(store.snapshot!.courses.single.id, 'original');
      await revealImport(t, find.byKey(const Key('csv-confirm')));
      await t.tap(find.byKey(const Key('csv-confirm')));
      await waitForImport(t);
      expect(store.activeTimetableId, isNot(originalId));
      expect(store.snapshot!.changes, hasLength(2));
      expect(store.snapshot!.additions.single.id, 'extra');
      final original = await t.runAsync(() => store.readTimetable(originalId));
      expect(original!.courses.single.id, 'original');
      final history = await t.runAsync(
        () => store.loadImportHistory(store.activeTimetableId),
      );
      expect(history, hasLength(1));
      expect(state.committedId, isNotNull);
    },
  );
}
