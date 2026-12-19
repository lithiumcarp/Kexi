// R12f gate: element rebuilds per frame while popping a settings sub-page
// (button and predictive-back gesture) and while switching tabs. Before R12f
// the last pop frame rebuilt 1027 elements and a tab settle 1383 (the whole
// page subtree re-inflated); both caused the device-reported hitches.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_app.dart';
import 'package:ruqiclass_p0/r11/appearance_page.dart';
import 'package:ruqiclass_p0/r11/settings_tab.dart';

import 'p2_flow_test.dart' show waitForUi;

Future<void> _gesture(WidgetTester t, String method, [double p = 0]) async {
  final args = method == 'commitBackGesture' || method == 'cancelBackGesture'
      ? null
      : <String, dynamic>{'touchOffset': [10.0, 400.0], 'progress': p, 'swipeEdge': 0};
  await t.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/backgesture',
    const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
    (_) {},
  );
}

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets('pop cost probe', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    final dir = Directory.systemTemp.createTempSync('pop_');
    Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(path: '${dir.path}/s.db', factory: databaseFactoryFfi);
    await t.runAsync(() async {
      final r = await open();
      await r.save(ScheduleSnapshot(
        term: TeachingTerm(id: 't', firstMonday: CalendarDate(2026, 9, 7), totalWeeks: 18),
        courses: [Course(id: 'c', fullName: '高等数学', colorValue: 0xFF6275AF)],
        rules: [MeetingRule(id: 'r', courseId: 'c', weekday: 1, startMinute: 540, endMinute: 630, weeks: WeekPattern.range(1, 18))],
      ));
      await r.savePreferences(const LocalPreferences(
        quotesEnabled: false,
        reminderPrompted: true,
        developerMode: true,
        predictiveBack: true,
      ));
      await r.close();
    });
    await t.pumpWidget(TimetableP2App(openRepository: open, now: () => DateTime(2026, 9, 14, 7)));
    await waitForUi(t, find.byKey(const Key('p2-home-date')));
    await t.tap(find.byKey(const Key('p2-nav-3')));
    await t.pumpAndSettle();

    final perAll = <String, List<int>>{};
    final counts = <String, int>{};
    var frameTotal = 0;
    final rebuilt = <Element>{};
    void roots(String label) {
      final r = <String, int>{};
      for (final e in rebuilt) {
        var has = false;
        e.visitAncestorElements((a) {
          if (rebuilt.contains(a)) { has = true; return false; }
          return true;
        });
        if (!has) {
          final chain = <String>[];
          e.visitAncestorElements((a) { if (chain.length < 6) chain.add(a.widget.runtimeType.toString()); return chain.length < 6; });
          final k = '${e.widget.runtimeType} <- ${chain.join(' <- ')}';
          r[k] = (r[k] ?? 0) + 1;
        }
      }
      debugPrint('[$label] dirty roots (${rebuilt.length}): ${r.entries.map((e) => '${e.value}x ${e.key}').join('\n   ')}');
    }
    debugOnRebuildDirtyWidget = (e, _) {
      frameTotal++;
      rebuilt.add(e);
      final n = e.widget.runtimeType.toString();
      counts[n] = (counts[n] ?? 0) + 1;
    };
    Future<void> openPage() async {
      await t.ensureVisible(find.byKey(const Key('settings-appearance')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('settings-appearance')));
      await waitForUi(t, find.byType(R11AppearancePage));
      await t.pumpAndSettle();
    }
    Future<void> frames(String label) async {
      final per = <int>[];
      perAll[label] = per;
      for (var i = 0; i < 24; i++) {
        frameTotal = 0;
        rebuilt.clear();
        await t.pump(const Duration(milliseconds: 16));
        per.add(frameTotal);
        if (frameTotal > 60) roots('$label#$i');
      }
      final top = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      debugPrint('[$label] rebuilds/frame: $per');
      debugPrint('[$label] top: ${top.take(14).map((e) => '${e.key}=${e.value}').join(', ')}');
      counts.clear();
    }

    await openPage();
    counts.clear();
    frameTotal = 0;
    t.state<NavigatorState>(find.byType(Navigator).first).maybePop();
    await frames('button-pop');
    await t.pumpAndSettle();
    expect(find.byType(R11SettingsContent), findsOneWidget);

    await openPage();
    counts.clear();
    await _gesture(t, 'startBackGesture', 0);
    for (final p in [.1, .2, .3, .4]) {
      await _gesture(t, 'updateBackGestureProgress', p);
      await t.pump(const Duration(milliseconds: 16));
    }
    final snaps = t.widgetList<SnapshotWidget>(find.byType(SnapshotWidget, skipOffstage: false)).where((w) => w.controller.allowSnapshotting).length;
    debugPrint('[gesture] snapshots active during drag: $snaps');
    await frames('gesture-drag-tail');
    await _gesture(t, 'commitBackGesture');
    frameTotal = 0;
    final snaps2 = <int>[];
    for (var i = 0; i < 16; i++) {
      await t.pump(const Duration(milliseconds: 16));
      snaps2.add(t.widgetList<SnapshotWidget>(find.byType(SnapshotWidget, skipOffstage: false)).where((w) => w.controller.allowSnapshotting).length);
    }
    debugPrint('[gesture-commit] snapshots per frame: $snaps2');
    await frames('gesture-commit-rest');
    await t.pumpAndSettle();
    counts.clear();
    for (final tab in [0, 1, 2, 3]) {
      await t.tap(find.byKey(Key('p2-nav-$tab')));
      await frames('tab->$tab');
      await t.pumpAndSettle();
    }
    // R13: a second visit to tab 0. The first one may rebuild the home page
    // once because the cache was invalidated by a real data change at start
    // (reminder status); a warm visit must not.
    await t.tap(find.byKey(const Key('p2-nav-0')));
    await frames('tab->0-warm');
    await t.pumpAndSettle();
    debugOnRebuildDirtyWidget = null;
    // First two pop frames rebuild the navigator and unhide the shell route
    // (inherent); nothing after that may re-inflate a page.
    expect(perAll['button-pop']!.skip(2).every((n) => n < 120), true, reason: '${perAll['button-pop']}');
    // R13: the dock no longer rebuilds whole per pager frame (was 82-86,
    // now ~15) and a settle no longer rebuilds the shell (was ~205).
    for (final tab in ['1', '2', '3', '0-warm']) {
      expect(perAll['tab->$tab']!.every((n) => n < 150), true, reason: 'tab $tab ${perAll['tab->$tab']}');
      expect(perAll['tab->$tab']!.skip(3).take(12).every((n) => n < 40), true, reason: 'mid-swipe tab $tab ${perAll['tab->$tab']}');
    }
    await t.pumpWidget(const SizedBox());
  });
}
