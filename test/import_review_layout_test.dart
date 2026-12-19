import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/importing/import_document.dart';
import 'package:ruqiclass_p0/domain/csv_import.dart';
import 'package:ruqiclass_p0/p2_csv_import.dart';
import 'package:ruqiclass_p0/p2_import_editors.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'import_ui_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  Future<dynamic> open(WidgetTester t, String text) async {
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
    t.view.physicalSize = const Size(700, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: P2CsvImportPage(
          store: store,
          decoder: (r) async => parseSmartImport(r),
        ),
      ),
    );
    await t.pumpAndSettle();
    final dynamic state = t.state(find.byType(P2CsvImportPage));
    unawaited(
      state.reparse(SmartImportRequest(name: 'example.csv', text: text))
          as Future<void>,
    );
    await waitForImport(t);
    return state;
  }

  const periodRows =
      '课程名称,星期,课时,教学周,教师,地点\n数学,1,1,3-8,张老师,A101\n数学,3,2,4-8,李老师,B202\n英语,未知,3,3-8,王老师,C303\n';

  testWidgets(
    'four review sections stay in order for missing and complete data',
    (t) async {
      final dynamic state = await open(t, periodRows);
      await flushImportDraft(t);
      Future<void> checkOrder() async {
        final positions = <double>[];
        for (final title in ['课表预览', '校历安排', '作息安排', '已识别课程']) {
          final finder = find.text(title).first;
          await revealImport(t, finder);
          positions.add(t.getTopLeft(finder).dy + state.scroll.offset);
        }
        expect(positions, orderedEquals([...positions]..sort()));
      }

      await checkOrder();
      state.changed(() {
        state.monday = CalendarDate(2026, 9, 28);
        state.weeks.text = '20';
      });
      await flushImportDraft(t);
      await t.pumpAndSettle();
      await checkOrder();
      expect(find.byKey(const Key('import-verified-settings')), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'calendar completion does not move or dismiss the weeks field halfway through typing',
    (t) async {
      final dynamic state = await open(
        t,
        '课程名称,星期,开始时间,结束时间,教学周\n数学,1,08:30,09:10,1\n',
      );
      state.changed(() {
        state.monday = CalendarDate(2026, 9, 28);
      });
      await t.pumpAndSettle();
      final field = find.byKey(const Key('import-total-weeks'));
      await revealImport(t, field);
      await t.tap(field);
      await t.enterText(field, '1');
      await t.pumpAndSettle();
      expect(field, findsOneWidget);
      await t.enterText(field, '12');
      await t.pumpAndSettle();
      expect(state.weeks.text, '12');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('import-missing-section')), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'mixed dated and weekly rows are not aligned using an invented semester start',
    (t) async {
      await open(
        t,
        '课程名称,星期,开始时间,结束时间,教学周,日期\n数学,1,08:30,09:10,3-8,\n英语,2,10:00,10:40,,2026-10-20\n',
      );
      final preview = find.byKey(const Key('import-inline-preview'));
      expect(
        find.descendant(of: preview, matching: find.text('数学')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: preview, matching: find.text('英语')),
        findsNothing,
      );
      expect(find.textContaining('1 条安排尚不能定位'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'incomplete data has a first-screen preview and fixed calendar section',
    (t) async {
      await open(t, periodRows);
      final preview = find.byKey(const Key('import-inline-preview'));
      expect(preview.hitTestable(), findsOneWidget);
      expect(find.textContaining('还需补充内容'), findsOneWidget);
      expect(find.byKey(const Key('import-missing-section')), findsNothing);
      expect(find.textContaining('文件周次'), findsWidgets);
      expect(find.textContaining('08:00'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'same names group together and problematic course expands with its source index intact',
    (t) async {
      final dynamic state = await open(t, periodRows);
      final problem = find.byKey(const Key('import-group-英语'));
      await revealImport(t, problem);
      expect(find.byKey(const Key('import-group-problem-英语')), findsOneWidget);
      await revealImport(t, find.byKey(const Key('csv-edit-2')));
      await t.tap(find.byKey(const Key('csv-edit-2')));
      await t.pumpAndSettle();
      expect(
        t
            .widget<P2ImportRowEditor>(find.byType(P2ImportRowEditor))
            .row
            .course
            .name,
        '英语',
      );
      Navigator.of(t.element(find.byType(P2ImportRowEditor))).pop();
      await t.pumpAndSettle();
      final math = find.byKey(const Key('import-group-数学'));
      await revealImport(t, math);
      expect(find.byKey(const Key('csv-edit-0')), findsNothing);
      await t.tap(math);
      await t.pumpAndSettle();
      await revealImport(t, find.byKey(const Key('csv-edit-0')));
      expect(find.textContaining('张老师'), findsWidgets);
      await revealImport(t, find.byKey(const Key('csv-edit-1')));
      expect(find.textContaining('李老师'), findsWidgets);
      expect(state.rows.length, 3);
      expect(state.rows[0].course.room, 'A101');
      expect(state.rows[1].course.room, 'B202');
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'preview changes immediately after editing and navigates to the corresponding arrangement',
    (t) async {
      final dynamic state = await open(t, periodRows);
      state.changed(() {
        state.rows[0] = state.rows[0].copyWith(
          course: state.rows[0].course.copyWith(name: '线性代数'),
        );
      });
      await t.pumpAndSettle();
      final preview = find.byKey(const Key('import-inline-preview'));
      expect(
        find.descendant(of: preview, matching: find.text('线性代数')),
        findsOneWidget,
      );
      await t.tap(find.byKey(const Key('import-preview-row-0')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('csv-edit-0')).hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'expanded preview keeps the selected week and returns to the selected source arrangement',
    (t) async {
      await open(t, periodRows);
      await t.tap(find.byTooltip('预览下一周'));
      await t.pumpAndSettle();
      await t.tap(find.text('展开查看'));
      await t.pumpAndSettle();
      expect(find.text('预览第 4 周 · 文件周次'), findsOneWidget);
      await t.tap(find.byKey(const Key('import-preview-row-1')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('csv-edit-1')).hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'a newly selected document starts at its first populated week even when the old week is valid',
    (t) async {
      final dynamic state = await open(
        t,
        '首周日期,2026-09-28\n总教学周数,20\n课程名称,星期,开始时间,结束时间,教学周\n数学,1,08:30,09:10,1\n',
      );
      expect(find.text('第 1 / 20 教学周'), findsOneWidget);
      unawaited(
        state.reparse(
          const SmartImportRequest(
            name: 'next.csv',
            text: '首周日期,2026-09-28\n总教学周数,20\n课程名称,星期,开始时间,结束时间,教学周\n英语,2,10:00,10:40,10-12\n',
          ),
        ) as Future<void>,
      );
      await waitForImport(t);
      expect(find.text('第 10 / 20 教学周'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'completed clock import retains fixed sections and keeps confirm visible when scrolled',
    (t) async {
      final dynamic state = await open(
        t,
        '首周日期,2026-09-28\n总教学周数,20\n课程名称,星期,开始时间,结束时间,教学周\n数学,1,11:55,12:35,1-16\n',
      );
      expect(state.monday, CalendarDate(2026, 9, 28));
      expect(find.text('信息已完整'), findsOneWidget);
      expect(find.byKey(const Key('import-missing-section')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('import-inline-preview')),
          matching: find.textContaining('11:55'),
        ),
        findsWidgets,
      );
      final confirm = find.byKey(const Key('csv-confirm'));
      final original = t.getTopLeft(confirm);
      await t.drag(find.byType(Scrollable).first, const Offset(0, -600));
      await t.pumpAndSettle();
      expect(confirm.hitTestable(), findsOneWidget);
      expect(t.getTopLeft(confirm), original);
      expect(t.widget<FilledButton>(confirm).onPressed, isNotNull);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'large same-name course locates a late arrangement without building all rows',
    (t) async {
      final dynamic state = await open(t, periodRows);
      state.changed(() {
        state.rows = List.generate(
          500,
          (i) => SmartImportRow(
            course: CsvCourseRow(
              line: i + 2,
              name: '数学',
              weekday: i == 499 ? '未知' : '1',
              periods: '1',
              weeks: '3-8',
              room: 'A$i',
            ),
            issues: i == 499 ? const ['星期需要核对'] : const [],
          ),
        );
      });
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('import-problem-summary')));
      await t.pumpAndSettle();
      expect(
        find.byKey(const Key('csv-edit-499')).hitTestable(),
        findsOneWidget,
      );
      final editors = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key as ValueKey<String>).value.startsWith('csv-edit-'),
      );
      expect(editors.evaluate().length, lessThanOrEqualTo(30));
      expect(state.rows[499].course.room, 'A499');
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'narrow dark large-text review remains usable and restores an edited draft',
    (t) async {
      final dynamic state = await open(t, periodRows);
      t.view.physicalSize = const Size(380, 844);
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.7),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: P2CsvImportPage(
            store: state.widget.store,
            decoder: (r) async => parseSmartImport(r),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.byKey(const Key('csv-confirm')).hitTestable(),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
      await flushImportDraft(t);
      final drafts = await t.runAsync(
        () =>
            state.widget.store.loadImportDrafts()
                as Future<List<Map<String, dynamic>>>,
      );
      expect(drafts, isNotEmpty);
      unawaited(state.resume(drafts!.first) as Future<void>);
      await waitForImport(t);
      expect(state.rows.length, 3);
      expect(find.byKey(const Key('import-inline-preview')), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
