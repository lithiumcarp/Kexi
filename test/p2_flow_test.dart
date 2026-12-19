import 'clock_wheel_driver.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';
import 'package:ruqiclass_p0/p2_app.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> waitForUi(WidgetTester tester, Finder target) async {
  for (var attempt = 0; attempt < 30; attempt++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    if (target.evaluate().isNotEmpty) {
      await tester.pumpAndSettle();
      return;
    }
  }
  throw TestFailure('Timed out waiting for $target');
}

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets(
    'empty first use saves a real term, periods and tapped-grid class',
    (tester) async {
      final hapticCalls = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            hapticCalls.add(call.arguments);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final folder = Directory.systemTemp.createTempSync('p2_ui_flow_');
      final dbPath = path.join(folder.path, 'schedule.db');
      Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
        path: dbPath,
        factory: databaseFactoryFfi,
      );

      await tester.pumpWidget(TimetableP2App(openRepository: open));
      await waitForUi(tester, find.byKey(const Key('setup-entry-manual')));
      expect(find.byKey(const Key('setup-entry-csv')), findsOneWidget);
      await tester.tap(find.byKey(const Key('setup-entry-manual')));
      await tester.pumpAndSettle();
      await waitForUi(tester, find.text('校历时间设置'));
      expect(find.text('校历时间设置'), findsOneWidget);
      expect(find.byKey(const Key('p2-brand-header')), findsNothing);
      expect(find.byKey(const Key('p2-setup-term-card')), findsOneWidget);
      expect(find.text('P0 演示数据'), findsNothing);

      final now = DateTime.now();
      final first = DateTime(now.year, now.month, 1);
      final monday = first.add(Duration(days: (8 - first.weekday) % 7));
      final mondayDate = CalendarDate(monday.year, monday.month, monday.day);
      await tester.tap(find.byKey(const Key('第一教学周的周一-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('date-${mondayDate.iso}')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('setup-total-weeks')), '20');
      await tester.tap(find.byKey(const Key('setup-next')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(find.text('校历时间设置'), findsOneWidget);
      expect(find.text('建立学校作息'), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('建立学校作息'), findsOneWidget);
      expect(find.text('校历时间设置'), findsNothing);
      expect(find.text('课时数'), findsNWidgets(2));
      expect(find.byKey(const Key('p2-setup-morning-card')), findsOneWidget);

      await tester.tap(find.byKey(const Key('上午第一节开始-button')));
      await tester.pumpAndSettle();
      await selectClockWheel(tester, '上午第一节开始', '08:30');
      await tester.tap(find.text('确定').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('setup-morning-count')), '2');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('generate-periods')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('generate-periods')));
      await tester.pumpAndSettle();
      expect(find.text('第 1 节'), findsOneWidget);
      expect(find.text('第 1 段'), findsNothing);
      await tester.scrollUntilVisible(
        find.byKey(const Key('confirm-periods')),
        260,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('confirm-periods')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-periods')));
      await waitForUi(tester, find.byKey(const Key('setup-appearance-skip')));
      expect(find.text('界面设置'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('setup-appearance-skip')),
      );
      await tester.tap(find.byKey(const Key('setup-appearance-skip')));
      await waitForUi(tester, find.byKey(const Key('setup-profile-skip')));
      expect(find.text('个人资料设置'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('setup-profile-skip')));
      await tester.tap(find.byKey(const Key('setup-profile-skip')));
      await waitForUi(tester, find.byKey(const Key('home-shiguang')));
      expect(find.byKey(const Key('home-shiguang')), findsOneWidget);
      expect(hapticCalls, ['HapticFeedbackType.lightImpact']);
      hapticCalls.clear();
      expect(find.text('去追逐于无尽的狂野吧'), findsOneWidget);
      expect(find.text('未来36小时以上均无课程'), findsOneWidget);

      await tester.tap(find.byKey(const Key('p2-nav-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('p2-nav-1')));
      await tester.pumpAndSettle();
      expect(hapticCalls, ['HapticFeedbackType.selectionClick']);
      final initialWeek =
          TeachingTerm(
            id: 'test-term',
            firstMonday: mondayDate,
            totalWeeks: 20,
          ).weekOf(CalendarDate(now.year, now.month, now.day)) ??
          1;
      for (var week = initialWeek; week > 1; week--) {
        await tester.tap(find.byKey(const Key('p2-prev-week')));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('第 1 / 20 教学周'), findsOneWidget);
      hapticCalls.clear();
      await tester.tap(find.byKey(const Key('p2-empty-1-slot-1')));
      await tester.pumpAndSettle();
      expect(find.text('添加课程安排'), findsOneWidget);
      expect(find.byKey(const Key('p2-brand-header')), findsNothing);
      expect(find.byKey(const Key('p2-back-control')), findsOneWidget);
      expect(find.byKey(const Key('p2-meeting-course-card')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('p2-meeting-schedule-card')),
        180,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('p2-form-sheet')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.byKey(const Key('p2-meeting-schedule-card')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('meeting-new-name')),
        -180,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('p2-form-sheet')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.enterText(
        find.byKey(const Key('meeting-new-name')),
        '测试课程甲',
      );
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('meeting-save')),
        280,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('p2-form-sheet')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      // Exercise an actual failed SQLite commit through the UI, then retry.
      await tester.runAsync(() async {
        final raw = await databaseFactoryFfi.openDatabase(dbPath);
        await raw.execute(
          "CREATE TRIGGER reject_haptic_save BEFORE INSERT ON courses BEGIN SELECT RAISE(FAIL, 'haptic test write rejected'); END",
        );
      });
      await tester.tap(find.byKey(const Key('meeting-save')));
      await waitForUi(
        tester,
        find.textContaining('haptic test write rejected'),
      );
      expect(hapticCalls, isEmpty);
      expect(find.byKey(const Key('meeting-save')), findsOneWidget);
      await tester.runAsync(() async {
        final raw = await databaseFactoryFfi.openDatabase(dbPath);
        expect(await raw.query('courses'), isEmpty);
        await raw.execute('DROP TRIGGER reject_haptic_save');
      });
      // Wait for the failure snackbar to leave the save button unobscured.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('meeting-save')));
      await tester.tap(find.byKey(const Key('meeting-save')));
      await waitForUi(tester, find.text('测试课程甲'));
      expect(find.text('测试课程甲'), findsWidgets);
      expect(hapticCalls, ['HapticFeedbackType.lightImpact']);

      await tester.tap(find.byKey(const Key('p2-empty-2-slot-1')));
      await tester.pumpAndSettle();
      expect(find.text('复用已有课程'), findsOneWidget);
      await tester.ensureVisible(find.text('单周'));
      await tester.tap(find.text('单周'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('meeting-save')));
      await tester.tap(find.byKey(const Key('meeting-save')));
      await waitForUi(tester, find.byKey(const Key('p2-nav-1')));
      expect(find.byKey(const Key('p2-empty-2-slot-1')), findsNothing);
      await tester.tap(find.byKey(const Key('p2-next-week')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('p2-empty-2-slot-1')), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        final reopened = await open();
        final persisted = await reopened.load();
        expect(persisted.term!.firstMonday, mondayDate);
        expect(persisted.periods, hasLength(2));
        expect(persisted.periods.first.startMinute, 510);
        expect(persisted.rules, hasLength(2));
        expect(persisted.rules.map((rule) => rule.courseId).toSet(), {
          persisted.courses.single.id,
        });
        expect(
          persisted.rules.singleWhere((rule) => rule.weekday == 1).slotId,
          'slot-1',
        );
        expect(
          persisted.rules.singleWhere((rule) => rule.weekday == 2).weeks.kind,
          WeekPatternKind.odd,
        );
        expect(persisted.courses.single.fullName, '测试课程甲');
        await reopened.close();
        await databaseFactoryFfi.deleteDatabase(dbPath);
        await folder.delete(recursive: true);
      });
    },
  );

  testWidgets('detail returns cleanly; one cancellation can be restored', (
    tester,
  ) async {
    final hapticCalls = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          hapticCalls.add(call.arguments);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final folder = Directory.systemTemp.createTempSync('p2_change_flow_');
    final dbPath = path.join(folder.path, 'schedule.db');
    Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
      path: dbPath,
      factory: databaseFactoryFfi,
    );
    final now = DateTime.now();
    final monday = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
    final firstMonday = CalendarDate(monday.year, monday.month, monday.day);
    await tester.runAsync(() async {
      final repository = await open();
      await repository.save(
        ScheduleSnapshot(
          term: TeachingTerm(id: 't', firstMonday: firstMonday, totalWeeks: 3),
          periods: [
            PeriodSlot(
              id: 'a',
              label: '1–2',
              startMinute: 510,
              endMinute: 600,
              order: 0,
            ),
          ],
          courses: [Course(id: 'c', fullName: '合成验证课')],
          rules: [
            MeetingRule(
              id: 'r',
              courseId: 'c',
              weekday: 1,
              slotId: 'a',
              weeks: WeekPattern.range(1, 3),
            ),
          ],
        ),
      );
      await repository.close();
    });

    await tester.pumpWidget(TimetableP2App(openRepository: open));
    await waitForUi(tester, find.byKey(const Key('home-shiguang')));
    await tester.tap(find.byKey(const Key('p2-nav-1')));
    await tester.pumpAndSettle();
    final card = find.byKey(Key('p2-card-grid-r@${firstMonday.iso}'));
    expect(card, findsOneWidget);
    hapticCalls.clear();
    // Widget animation time is virtual; let the real monotonic throttle expire
    // as it would during the visible tab transition on a device.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 160)),
    );
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('修改范围'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('修改范围'), findsNothing);
    expect(hapticCalls, ['HapticFeedbackType.selectionClick']);
    expect(tester.takeException(), isNull);

    await tester.tap(card);
    await tester.pumpAndSettle();
    await tester.tap(find.text('只改这一次'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('这一次停课'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('这一次停课'));
    await waitForUi(tester, find.byKey(const Key('p2-empty-1-a')));
    expect(card, findsNothing);
    expect(find.text('已设置这一次停课'), findsOneWidget);
    expect(
      hapticCalls.where((value) => value == 'HapticFeedbackType.lightImpact'),
      hasLength(1),
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('p2-nav-3')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('my-course-management')));
    await tester.tap(find.byKey(const Key('my-course-management')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('恢复'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('单次停课'), findsOneWidget);
    await tester.tap(find.text('恢复'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();
    expect(find.text('单次停课'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('p2-nav-1')));
    await tester.pumpAndSettle();
    expect(card, findsOneWidget);

    final movedDate = firstMonday.addDays(1);
    await tester.tap(card);
    await tester.pumpAndSettle();
    await tester.tap(find.text('只改这一次'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('实际日期-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('date-${movedDate.iso}')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('single-save')),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('single-save')));
    await waitForUi(tester, find.byKey(const Key('p2-empty-1-a')));
    expect(card, findsOneWidget);
    expect(find.text('已保存这一次课程'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final repository = await open();
      final loaded = await repository.load();
      expect(loaded.changes, hasLength(1));
      expect(loaded.changes.single.originId, 'r@${firstMonday.iso}');
      expect(loaded.changes.single.actualDate, movedDate);
      final resolver = OccurrenceResolver(loaded);
      expect(resolver.forDate(firstMonday), isEmpty);
      expect(
        resolver.forDate(movedDate).single.originId,
        'r@${firstMonday.iso}',
      );
      await repository.close();
      await databaseFactoryFfi.deleteDatabase(dbPath);
      await folder.delete(recursive: true);
    });
  });
}
