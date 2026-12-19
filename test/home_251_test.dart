import 'package:ruqiclass_p0/p4_reminder_check.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_app.dart';

import 'package:ruqiclass_p0/r11/tables_tab.dart';
import 'package:ruqiclass_p0/p2_primary_pager.dart';
import 'package:ruqiclass_p0/local_reminders.dart';

import 'p2_flow_test.dart' show waitForUi;

void main() {
  setUpAll(sqfliteFfiInit);
  Future<void> mount(
    WidgetTester t,
    List<AddedOccurrence> additions,
    DateTime Function() now,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final dir = Directory.systemTemp.createTempSync('home251_');
    Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
      path: '${dir.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
    await t.runAsync(() async {
      final r = await open();
      await r.save(
        ScheduleSnapshot(
          term: TeachingTerm(
            id: 't',
            firstMonday: CalendarDate(2026, 10, 12),
            totalWeeks: 20,
          ),
          periods: [
            PeriodSlot(
              id: 's',
              label: '第1节',
              startMinute: 540,
              endMinute: 585,
              order: 0,
            ),
          ],
          courses: [Course(id: 'c', fullName: '测试课')],
          additions: additions,
        ),
      );
      await r.savePreferences(
        const LocalPreferences(
          quotesEnabled: false,
          reminderPrompted: true,
          optionalSetupStage: OptionalSetupStage.done,
        ),
      );
      await r.close();
    });
    addTearDown(() async {
      await t.pumpWidget(const SizedBox());
      await t.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await dir.delete(recursive: true);
      });
    });
    await t.pumpWidget(TimetableP2App(openRepository: open, now: now));
    await waitForUi(t, find.byKey(const Key('p2-home-date')));
  }

  AddedOccurrence course(String id, int day) => AddedOccurrence(
    id: id,
    courseId: 'c',
    actualDate: CalendarDate(2026, 10, day),
    startMinute: 540,
    endMinute: 585,
  );

  testWidgets('37 hours free hides upcoming list and uses 36-hour copy', (
    t,
  ) async {
    await mount(t, [course('later', 14)], () => DateTime(2026, 10, 12, 20));
    expect(find.text('去追逐于无尽的狂野吧'), findsOneWidget);
    expect(find.text('未来36小时以上均无课程'), findsOneWidget);
    expect(find.text('接下来的安排'), findsNothing);
  });
  testWidgets(
    'finished today shows tomorrow then rolls over exactly at midnight',
    (t) async {
      var now = DateTime(2026, 10, 12, 23, 59, 50);
      await mount(t, [course('past', 12), course('tomorrow', 13)], () => now);
      expect(find.text('今日任务都已完毕，好好休息一下吧'), findsOneWidget);
      expect(find.text('下一节课程'), findsNothing);
      expect(find.byKey(const Key('p2-timeline-tomorrow')), findsOneWidget);
      expect(find.byKey(const Key('p2-timeline-past')), findsOneWidget);
      now = DateTime(2026, 10, 13);
      await t.pump(const Duration(seconds: 11));
      await t.pumpAndSettle();
      expect(find.text('今日任务都已完毕，好好休息一下吧'), findsNothing);
      expect(find.text('下一节课程'), findsOneWidget);
      expect(find.byKey(const Key('p2-timeline-tomorrow')), findsOneWidget);
      expect(find.byKey(const Key('p2-timeline-past')), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('no courses today does not claim all tasks finished', (t) async {
    await mount(t, [course('tomorrow', 13)], () => DateTime(2026, 10, 12, 20));
    expect(find.text('今日任务都已完毕，好好休息一下吧'), findsNothing);
    expect(find.text('下一节课程'), findsOneWidget);
  });
  testWidgets('unrelated shell rebuilds retain date timer; resume rearms it', (
    t,
  ) async {
    var reads = 0;
    var now = DateTime(2026, 10, 12, 20);
    DateTime clock() {
      if (StackTrace.current.toString().contains('_scheduleDateRefresh')) {
        reads++;
      }
      return now;
    }

    await mount(t, [course('tomorrow', 13)], clock);
    final before = reads;
    expect(before, 1);
    final shell = t.element(
      find.byWidgetPredicate((w) => w.runtimeType.toString() == '_P2Shell'),
    );
    for (var i = 0; i < 10; i++) {
      shell.markNeedsBuild();
      await t.pump();
    }
    expect(reads, before);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    now = DateTime(2026, 10, 13, 10);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(reads, before + 1);
    expect(find.byKey(const Key('p2-timeline-tomorrow')), findsOneWidget);
  });

  testWidgets(
    'cached home updates reminder check and re-arms after same-store edit',
    (t) async {
      var reads = 0;
      DateTime clock() {
        if (StackTrace.current.toString().contains('_scheduleDateRefresh')) {
          reads++;
        }
        return DateTime(2026, 10, 12, 20);
      }

      await mount(t, [course('tomorrow', 13)], clock);
      final pager = t.state<P2PrimaryPagerState>(find.byType(P2PrimaryPager));
      pager.goTo(2);
      await t.pumpAndSettle();
      final store = t.widget<R11TablesContent>(find.byType(R11TablesContent)).store;
      pager.goTo(0);
      await t.pumpAndSettle();
      store.preferences = store.preferences.copyWith(remindersEnabled: true);
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      store.notifyListeners();
      await t.pumpAndSettle();
      expect(find.byType(P4ReminderCheckBanner), findsNothing);
      store.reminderStatus = const ReminderStatus({'checkNeeded': true});
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      store.notifyListeners();
      await t.pumpAndSettle();
      expect(find.byType(P4ReminderCheckBanner), findsOneWidget);
      final before = reads;
      final old = store.snapshot!;
      store.snapshot = ScheduleSnapshot(
        term: old.term,
        periods: old.periods,
        courses: old.courses,
        additions: [course('new', 14)],
      );
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      store.notifyListeners();
      await t.pumpAndSettle();
      expect(reads, before + 1);
      expect(find.byKey(const Key('p2-timeline-tomorrow')), findsNothing);
    },
  );
}
