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

  test(
    'A/B geometry: 66/52 dock, 50/44 orb, B orb on the dock centre line',
    () {
      const screen = Size(390, 844);
      const safe = EdgeInsets.only(bottom: 24);
      final a = R11DockGeometry.compute(screen, safe, 0);
      final b = R11DockGeometry.compute(screen, safe, 1);
      expect(
        (a.dock.height, a.orb.width, b.dock.height, b.orb.width),
        (66.0, 50.0, 52.0, 44.0),
      );
      expect(b.orb.center.dy, closeTo(b.dock.center.dy, .001));
      expect(
        a.orb.bottom,
        lessThan(a.dock.top),
        reason: 'A: orb sits above-right',
      );
      expect(
        b.orb.left,
        greaterThan(b.dock.right),
        reason: 'B: orb beside the dock',
      );
      expect(a.dock.bottom, b.dock.bottom, reason: 'dock bottom never jumps');
      final mid = R11DockGeometry.compute(screen, safe, .5);
      expect(mid.dock.height, 59);
      expect(a.labelOpacity, 1);
      expect(b.labelOpacity, 0);
    },
  );

  testWidgets(
    '4 tabs, settings -> appearance -> glass off, editor add/undo/redo/resize/save',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final dir = Directory.systemTemp.createTempSync('r11ui_');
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
              firstMonday: CalendarDate(2026, 9, 7),
              totalWeeks: 18,
            ),
            courses: [
              Course(
                id: 'calc',
                fullName: '高等数学',
                shortName: '高数',
                colorValue: 0xFF6275AF,
                iconKey: 'calculator',
              ),
            ],
            rules: [
              MeetingRule(
                id: 'calc-mon',
                courseId: 'calc',
                weekday: 1,
                startMinute: 540,
                endMinute: 630,
                weeks: WeekPattern.range(1, 18),
              ),
            ],
          ),
        );
        await r.savePreferences(
          const LocalPreferences(quotesEnabled: false, reminderPrompted: true),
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
      await t.pumpWidget(
        TimetableP2App(
          openRepository: open,
          now: () => DateTime(2026, 9, 14, 7),
        ),
      );
      await waitForUi(t, find.byKey(const Key('p2-home-date')));

      // Four equal cells.
      final widths = [
        for (var i = 0; i < 4; i++)
          t.getSize(find.byKey(Key('p2-nav-$i'))).width,
      ];
      expect(widths.toSet().length, 1);
      expect(find.text('课表集'), findsWidgets);

      // Week tab: free-time schedule defaults to the single-day timeline.
      await t.tap(find.byKey(const Key('p2-nav-1')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('r11-day-timeline')), findsOneWidget);

      await t.tap(find.byKey(const Key('p2-nav-3')));
      await t.pumpAndSettle();
      expect(find.byType(R11SettingsContent), findsOneWidget);
      // Center the row so the floating dock cannot intercept the tap.
      final appearance = find.byKey(const Key('settings-appearance'));
      await Scrollable.ensureVisible(t.element(appearance), alignment: .45);
      await t.pumpAndSettle();
      await t.tap(appearance);
      await waitForUi(t, find.byType(R11AppearancePage));
      final selector = find.byKey(const Key('frosted-blur-quality'));
      expect(find.text('高级材质'), findsOneWidget);
      expect(find.byKey(const Key('glass-effective')), findsNothing);
      expect(selector, findsNothing);
      final frosted = find.byKey(const Key('glass-mode-frosted'));
      await Scrollable.ensureVisible(t.element(frosted), alignment: .45);
      await t.pumpAndSettle();
      await t.tap(frosted);
      await waitForUi(t, selector);
      final high = find.descendant(of: selector, matching: find.text('高质量'));
      await Scrollable.ensureVisible(t.element(high), alignment: .45);
      await t.pumpAndSettle();
      await t.tap(high);
      for (var i = 0; i < 60; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await t.pump();
        final ctx = t.element(find.byType(R11AppearancePage));
        if (P2GlassScope.of(ctx)!.effectiveQuality == GaussianQuality.high) {
          break;
        }
      }
      expect(t.widget<SegmentedButton<GaussianQuality>>(selector).selected, {
        GaussianQuality.high,
      });
      expect(
        P2GlassScope.of(t.element(find.byType(R11AppearancePage)))!
            .effectiveQuality,
        GaussianQuality.high,
      );
      final off = find.byKey(const Key('glass-mode-off'));
      await Scrollable.ensureVisible(t.element(off), alignment: .45);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('glass-mode-off')));
      for (var i = 0; i < 60; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pump();
        if (P2GlassScope.of(t.element(find.byType(R11AppearancePage)))!
                .requested ==
            GlassMode.off) {
          break;
        }
      }
      await t.pumpAndSettle();
      final ctx = t.element(find.byType(R11AppearancePage));
      final glass = P2GlassScope.of(ctx)!;
      expect(glass.requested, GlassMode.off);
      expect(glass.effective, EffectiveGlass.off);
      expect(selector, findsNothing);
      expect(find.byKey(const Key('p2-liquid-refraction')), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();

      // Tables tab -> editor.
      await t.tap(find.byKey(const Key('p2-nav-2')));
      await t.pumpAndSettle();
      final store = t
          .widget<R11TablesContent>(find.byType(R11TablesContent))
          .store;
      await t.tap(find.byKey(const Key('r11-open-editor')));
      await waitForUi(t, find.byType(R11DayEditorPage));
      final subjects = t.getRect(find.byKey(const Key('editor-subjects')));
      final actions = t.getRect(find.byKey(const Key('editor-actions')));
      expect(actions.top - subjects.bottom, closeTo(12, .01));
      expect(
        find.byKey(const Key('block-body-calc-mon@2026-09-14')),
        findsOneWidget,
      );

      await t.tap(find.byKey(const Key('editor-add')));
      await t.pumpAndSettle();
      expect(find.byType(GestureDetector).evaluate().isNotEmpty, isTrue);
      final added = find.byWidgetPredicate(
        (w) =>
            w.key is Key &&
            '${w.key}'.contains('block-body-') &&
            !'${w.key}'.contains('calc-mon'),
      );
      expect(added, findsOneWidget);
      await t.tap(find.byKey(const Key('editor-undo')));
      await t.pumpAndSettle();
      expect(added, findsNothing);
      await t.tap(find.byKey(const Key('editor-redo')));
      await t.pumpAndSettle();
      expect(added, findsOneWidget);

      // Select Monday block and drag its bottom handle +33px (= 30 min).
      await t.tap(find.byKey(const Key('block-body-calc-mon@2026-09-14')));
      await t.pumpAndSettle();
      await t.drag(
        find.byKey(const Key('block-handle-bottom')),
        const Offset(0, 33),
        warnIfMissed: false,
      );
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('editor-save')));
      for (
        var i = 0;
        i < 60 && find.byType(R11DayEditorPage).evaluate().isNotEmpty;
        i++
      ) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pump();
      }
      await t.pumpAndSettle();
      final rules = store.snapshot!.rules;
      expect(rules.length, 2);
      final mon = rules.singleWhere((r) => r.id == 'calc-mon');
      expect((mon.startMinute, mon.endMinute), (540, 660));
      expect(rules.where((r) => r.id != 'calc-mon').single.slotId, isNull);
      expect(find.byType(R11DayEditorPage), findsNothing);
    },
  );
}
