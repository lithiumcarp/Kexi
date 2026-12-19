// R11 C03 gate: 4-tab shell, A/B dock geometry, settings -> appearance ->
// glass off, and the single-day editor writing real data (add, undo/redo,
// handle resize, save). Synthetic data; Flutter test renderer, not a device.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_app.dart';
import 'package:ruqiclass_p0/r11/adaptive_dock.dart';
import 'package:ruqiclass_p0/r11/appearance_page.dart';
import 'package:ruqiclass_p0/r11/day_editor.dart';
import 'package:ruqiclass_p0/r11/glass_gate.dart';
import 'package:ruqiclass_p0/r11/glass_mode.dart';
import 'package:ruqiclass_p0/r11/settings_tab.dart';
import 'package:ruqiclass_p0/r11/tables_tab.dart';

import 'p2_flow_test.dart' show waitForUi;

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets('R12c: 单日/整周 toggle and day strip rebuild the cached week page', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final dir = Directory.systemTemp.createTempSync('r11ui_');
    Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(path: '${dir.path}/schedule.db', factory: databaseFactoryFfi);
    await t.runAsync(() async {
      final r = await open();
      await r.save(ScheduleSnapshot(
        term: TeachingTerm(id: 't', firstMonday: CalendarDate(2026, 9, 7), totalWeeks: 18),
        courses: [Course(id: 'calc', fullName: '高等数学', shortName: '高数', colorValue: 0xFF6275AF, iconKey: 'calculator')],
        rules: [MeetingRule(id: 'calc-mon', courseId: 'calc', weekday: 1, startMinute: 540, endMinute: 630, weeks: WeekPattern.range(1, 18))],
      ));
      await r.savePreferences(const LocalPreferences(quotesEnabled: false, reminderPrompted: true));
      await r.close();
    });
    addTearDown(() async {
      await t.pumpWidget(const SizedBox());
      await t.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await dir.delete(recursive: true);
      });
    });
    await t.pumpWidget(TimetableP2App(openRepository: open, now: () => DateTime(2026, 9, 14, 7)));
    await waitForUi(t, find.byKey(const Key('p2-home-date')));

    await t.tap(find.byKey(const Key('p2-nav-1')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('r11-day-timeline')), findsOneWidget);
    final seg = find.text('整周概览');
    await t.tap(seg, warnIfMissed: true);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('r11-day-timeline')), findsNothing);
    await t.tap(find.byKey(const Key('r11-day-strip-1')), warnIfMissed: true);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('r11-day-timeline')), findsOneWidget);
  });
  testWidgets('R12d: vertical drag on the day timeline scrolls the page', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final dir = Directory.systemTemp.createTempSync('r11ui_');
    Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(path: '${dir.path}/schedule.db', factory: databaseFactoryFfi);
    await t.runAsync(() async {
      final r = await open();
      await r.save(ScheduleSnapshot(
        term: TeachingTerm(id: 't', firstMonday: CalendarDate(2026, 9, 7), totalWeeks: 18),
        courses: [Course(id: 'calc', fullName: '高等数学', shortName: '高数', colorValue: 0xFF6275AF, iconKey: 'calculator')],
        rules: [MeetingRule(id: 'calc-mon', courseId: 'calc', weekday: 1, startMinute: 480, endMinute: 1260, weeks: WeekPattern.range(1, 18))],
      ));
      await r.savePreferences(const LocalPreferences(quotesEnabled: false, reminderPrompted: true));
      await r.close();
    });
    addTearDown(() async {
      await t.pumpWidget(const SizedBox());
      await t.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await dir.delete(recursive: true);
      });
    });
    await t.pumpWidget(TimetableP2App(openRepository: open, now: () => DateTime(2026, 9, 14, 7)));
    await waitForUi(t, find.byKey(const Key('p2-home-date')));

    await t.tap(find.byKey(const Key('p2-nav-1')));
    await t.pumpAndSettle();
    final tl = find.byKey(const Key('r11-day-timeline'));
    final before = t.getTopLeft(tl).dy;
    // R13: the day is taller (1.4 px/min); start on a visible point.
    await t.dragFrom(t.getTopLeft(tl) + const Offset(200, 160), const Offset(0, -300));
    await t.pumpAndSettle();
    expect(t.getTopLeft(tl).dy, lessThan(before - 100));
    // Swipe left on the timeline: next day, same tab.
    await t.dragFrom(t.getTopLeft(tl) + const Offset(200, 160), const Offset(-200, 0));
    await t.pumpAndSettle();
    expect(find.text('周课表'), findsWidgets);
    expect(
      t.widget<Semantics>(find.ancestor(of: find.byKey(const Key('r11-day-strip-2')), matching: find.byType(Semantics)).first).properties.selected,
      true,
    );
    // Dock: selection capsule and labels are centred in the dock.
    final dock = t.getRect(find.byKey(const Key('r11-dock')));
    final pill = t.getRect(find.byKey(const Key('p2-nav-indicator')));
    expect((pill.center.dy - dock.center.dy).abs(), lessThan(1));
    expect(pill.height, closeTo(dock.height - 10, 1));
    final cell = t.getRect(find.byKey(const Key('p2-nav-1')));
    expect((cell.center.dy - dock.center.dy).abs(), lessThan(1));
  });
}
