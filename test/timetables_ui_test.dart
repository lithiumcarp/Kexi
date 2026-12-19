import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:ruqiclass_p0/p2_timetables.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<P2Store> _store(WidgetTester tester) async {
  final folder = Directory.systemTemp.createTempSync('timetables_ui_');
  final store = P2Store(
    openRepository: () => SqliteScheduleRepository.open(
      path: '${folder.path}/schedule.db',
      factory: databaseFactoryFfi,
    ),
  );
  await tester.runAsync(() async {
    await store.load();
    await store.apply(
      (_) => ScheduleSnapshot(
        term: TeachingTerm(
          id: 'term',
          firstMonday: CalendarDate(2026, 10, 5),
          totalWeeks: 20,
        ),
        periods: [
          PeriodSlot(
            id: 'p1',
            label: '第 1 节',
            startMinute: 480,
            endMinute: 525,
            order: 0,
          ),
        ],
      ),
    );
  });
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    store.dispose();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      folder.deleteSync(recursive: true);
    });
  });
  return store;
}

Future<void> _open(WidgetTester tester, P2Store store) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            key: const Key('test-root'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) => Scaffold(
                  body: TextButton(
                    key: const Key('test-editor'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => P2TimetablesPage(store: store),
                      ),
                    ),
                    child: const Text('打开课表管理'),
                  ),
                ),
              ),
            ),
            child: const Text('首页'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('test-root')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('test-editor')));
  await tester.pumpAndSettle();
}

Future<void> _saved(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
  // Let the normal saved notification finish before reopening the manager.
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets('new blank validates names then returns past stale editors', (
    tester,
  ) async {
    final store = await _store(tester);
    final original = store.activeTimetableName;
    await _open(tester, store);
    await _tap(tester, 'timetables-new');
    await tester.enterText(find.byKey(const Key('timetable-name')), '   ');
    await _tap(tester, 'timetable-name-submit');
    expect(find.text('请输入课表名称'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('timetable-name')), 'a' * 25);
    await _tap(tester, 'timetable-name-submit');
    expect(find.text('课表名称最多 24 个字符'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('timetable-name')), original);
    await _tap(tester, 'timetable-name-submit');
    expect(find.text('已存在同名课表，请换一个名称'), findsOneWidget);
    expect(store.timetables, hasLength(1));
    await tester.enterText(find.byKey(const Key('timetable-name')), '  新学期  ');
    await _tap(tester, 'timetable-name-submit');
    await _saved(tester);
    expect(store.activeTimetableName, '新学期');
    expect(store.snapshot!.term, isNull);
    expect(find.byKey(const Key('test-root')), findsOneWidget);
    expect(find.byKey(const Key('test-editor')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rename stays in manager and final timetable cannot be deleted', (
    tester,
  ) async {
    final store = await _store(tester);
    final id = store.activeTimetableId;
    await _open(tester, store);
    expect(find.byKey(Key('timetable-delete-$id')), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.byKey(Key('timetable-delete-$id')))
          .onPressed,
      isNull,
    );
    await _tap(tester, 'timetable-rename-$id');
    await tester.enterText(find.byKey(const Key('timetable-name')), ' 本学期 ');
    await _tap(tester, 'timetable-name-submit');
    await _saved(tester);
    expect(store.activeTimetableName, '本学期');
    expect(find.byType(P2TimetablesPage), findsOneWidget);
    expect(find.text('当前使用'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'duplicate copies schedule and changing active clears old routes',
    (tester) async {
      final store = await _store(tester);
      final firstId = store.activeTimetableId;
      await _open(tester, store);
      await _tap(tester, 'timetables-copy');
      await tester.enterText(find.byKey(const Key('timetable-name')), '副本');
      await _tap(tester, 'timetable-name-submit');
      await _saved(tester);
      expect(store.snapshot!.periods.single.label, '第 1 节');
      expect(store.snapshot!.term!.totalWeeks, 20);
      final copyId = store.activeTimetableId;
      expect(copyId, isNot(firstId));
      expect(find.byKey(const Key('test-root')), findsOneWidget);
      await _open(tester, store);
      await _tap(tester, 'timetable-switch-$firstId');
      await _saved(tester);
      expect(store.activeTimetableId, firstId);
      expect(find.byKey(const Key('test-root')), findsOneWidget);
      await _open(tester, store);
      await _tap(tester, 'timetable-delete-$firstId');
      await _tap(tester, 'timetable-delete-confirm');
      await _saved(tester);
      expect(store.activeTimetableId, copyId);
      expect(find.byKey(const Key('test-root')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('inactive delete requires confirmation and keeps manager open', (
    tester,
  ) async {
    final store = await _store(tester);
    final firstId = store.activeTimetableId;
    await tester.runAsync(
      () => store.createTimetable('备用课表', copyCurrent: true),
    );
    await _open(tester, store);
    await _tap(tester, 'timetable-delete-$firstId');
    await _tap(tester, 'timetable-delete-cancel');
    expect(store.timetables, hasLength(2));
    await _tap(tester, 'timetable-delete-$firstId');
    await _tap(tester, 'timetable-delete-confirm');
    await _saved(tester);
    expect(store.timetables, hasLength(1));
    expect(find.byType(P2TimetablesPage), findsOneWidget);
    expect(find.byKey(Key('timetable-$firstId')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('full names remain readable in narrow and landscape large text', (
    tester,
  ) async {
    final store = await _store(tester);
    const name = '二〇二六学年第一学期文学与语言专业课表';
    await tester.runAsync(
      () => store.renameTimetable(store.activeTimetableId, name),
    );
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final brightness in Brightness.values) {
      for (final size in [const Size(375, 812), const Size(812, 375)]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(2),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: P2TimetablesPage(store: store),
          ),
        );
        await tester.pumpAndSettle();
        final nameFinder = find.byKey(
          Key('timetable-name-${store.activeTimetableId}'),
        );
        await tester.ensureVisible(nameFinder);
        await tester.pumpAndSettle();
        expect(find.text(name), findsOneWidget);
        expect(
          tester.renderObject<RenderParagraph>(nameFinder).didExceedMaxLines,
          isFalse,
        );
        expect(tester.takeException(), isNull);
      }
    }
  });
}
