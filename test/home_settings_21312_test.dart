import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_app.dart';
import 'package:ruqiclass_p0/r11/home_settings_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'p2_flow_test.dart' show waitForUi;

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets('home choices apply on relaunch and preserve free-time courses', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final dir = Directory.systemTemp.createTempSync('home21312_');
    Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
      path: '${dir.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
    Future<void> settleDb() => t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 80));
    });
    addTearDown(() async {
      await t.pumpWidget(const SizedBox());
      await settleDb();
      await dir.delete(recursive: true);
    });
    await t.runAsync(() async {
      final repo = await open();
      await repo.save(
        ScheduleSnapshot(
          term: TeachingTerm(
            id: 'term',
            firstMonday: CalendarDate(2026, 9, 7),
            totalWeeks: 12,
          ),
          courses: [
            Course(
              id: 'test',
              fullName: '样例研讨课',
              shortName: '研讨课',
              colorValue: 0xff527fae,
            ),
          ],
          rules: [
            MeetingRule(
              id: 'r',
              courseId: 'test',
              weekday: 1,
              startMinute: 540,
              endMinute: 630,
              weeks: WeekPattern.range(1, 12),
            ),
          ],
        ),
      );
      await repo.savePreferences(
        const LocalPreferences(
          launchPage: LaunchPage.timetable,
          timetableView: TimetableView.week,
          quotesEnabled: false,
          featureTips: false,
        ),
      );
      await repo.close();
    });
    Widget app() => TimetableP2App(
      openRepository: open,
      now: () => DateTime(2026, 9, 14, 7),
    );
    await t.pumpWidget(app());
    await waitForUi(t, find.byKey(const Key('p2-week-free-time')));
    expect(find.text('样例研讨课'), findsWidgets);
    await t.tap(find.byKey(const Key('p2-nav-3')));
    await t.pumpAndSettle();
    final entry = find.byKey(const Key('settings-home'));
    await Scrollable.ensureVisible(t.element(entry), alignment: .45);
    await t.pumpAndSettle();
    await t.tap(entry);
    await waitForUi(t, find.byType(R11HomeSettingsPage));
    expect(find.text('主页设置'), findsOneWidget);
    final launch = find.byKey(const Key('home-launch-page'));
    final view = find.byKey(const Key('home-timetable-view'));
    await t.tap(find.descendant(of: launch, matching: find.text('日程')));
    await settleDb();
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: view, matching: find.text('单日时间轴')));
    await settleDb();
    await t.pumpAndSettle();
    expect(t.widget<SegmentedButton<LaunchPage>>(launch).selected, {
      LaunchPage.agenda,
    });
    await t.pumpWidget(const SizedBox());
    await settleDb();
    await t.pumpWidget(app());
    await waitForUi(t, find.byKey(const Key('p2-home-date')));
    await t.tap(find.byKey(const Key('p2-nav-1')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('r11-day-timeline')), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
