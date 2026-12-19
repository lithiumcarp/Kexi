import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_forms.dart';
import 'package:ruqiclass_p0/p2_term_weeks.dart';
import 'package:ruqiclass_p0/p2_store.dart';

void main() {
  setUpAll(sqfliteFfiInit);
  late Directory dir;
  late SqliteScheduleRepository repo;
  late P2Store store;
  Future<void> load(WidgetTester t) async {
    await t.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('feedback253_');
      repo = await SqliteScheduleRepository.open(
        path: '${dir.path}/schedule.db',
        factory: databaseFactoryFfi,
      );
      await repo.save(
        ScheduleSnapshot(
          term: TeachingTerm(
            id: 't',
            firstMonday: CalendarDate(2026, 10, 19),
            totalWeeks: 19,
          ),
          periods: [
            PeriodSlot(
              id: 'p',
              label: '第1节',
              startMinute: 510,
              endMinute: 555,
              order: 0,
            ),
          ],
          courses: [
            Course(id: 'c', fullName: '测试-高等数学'),
            Course(id: 'free', fullName: '无安排课程'),
          ],
          rules: [
            MeetingRule(
              id: 'r',
              courseId: 'c',
              weekday: 1,
              slotId: 'p',
              weeks: WeekPattern.range(12, 19),
            ),
          ],
          additions: [
            AddedOccurrence(
              id: 'a',
              courseId: 'c',
              actualDate: CalendarDate(2026, 10, 20),
              startMinute: 870,
              endMinute: 910,
            ),
          ],
        ),
      );
      store = P2Store(openRepository: () async => repo);
      await store.load();
    });
    addTearDown(() async {
      await t.pumpWidget(const SizedBox());
      store.dispose();
      await t.runAsync(() async {
        await repo.close();
        await dir.delete(recursive: true);
      });
    });
  }

  testWidgets(
    'term reduction explains affected course persistently without changing data',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await load(t);
      await t.pumpWidget(MaterialApp(home: P2TermWeeksPage(store: store)));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('term-total-weeks')), '18');
      await t.ensureVisible(find.byKey(const Key('term-weeks-save')));
      await t.tap(find.byKey(const Key('term-weeks-save')));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 8));
      expect(find.byKey(const Key('calendar-save-error')), findsOneWidget);
      expect(find.textContaining('测试-高等数学'), findsOneWidget);
      expect(store.snapshot!.term!.totalWeeks, 19);
      expect((await t.runAsync(repo.load))!.rules.single.weeks.endWeek, 19);
      await t.enterText(find.byKey(const Key('term-total-weeks')), '20');
      await t.pump();
      expect(find.byKey(const Key('calendar-save-error')), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'referenced course explains counts and cannot open a destructive confirmation',
    (t) async {
      t.view.physicalSize = const Size(320, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await load(t);
      await t.pumpWidget(
        MaterialApp(
          home: P2CoursePage(store: store, courseId: 'c'),
        ),
      );
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('删除课程'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(
        find.byKey(const Key('course-delete-disabled-reason')),
        findsOneWidget,
      );
      expect(find.textContaining('1 条上课安排'), findsOneWidget);
      expect(find.textContaining('1 条单次补课'), findsOneWidget);
      expect(
        t.widget<TextButton>(find.widgetWithText(TextButton, '删除课程')).onPressed,
        isNull,
      );
      expect((await t.runAsync(repo.load))!.courses, hasLength(2));
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('unreferenced course retains cancel then confirmed deletion', (
    t,
  ) async {
    await load(t);
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => P2CoursePage(store: store, courseId: 'free'),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('删除课程'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(TextButton, '删除课程'));
    await t.pumpAndSettle();
    await t.tap(find.text('保留'));
    await t.pumpAndSettle();
    expect(store.snapshot!.courses, hasLength(2));
    await t.tap(find.widgetWithText(TextButton, '删除课程'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, '删除课程'));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await t.pumpAndSettle();
    expect((await t.runAsync(repo.load))!.courses.map((c) => c.id), ['c']);
  });
}
