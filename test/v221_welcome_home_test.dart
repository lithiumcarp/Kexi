import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_app.dart';
import 'package:ruqiclass_p0/p2_palette.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'p2_flow_test.dart' show waitForUi;

void main() {
  setUpAll(sqfliteFfiInit);
  Future<Future<SqliteScheduleRepository> Function()> fixture(
    WidgetTester t, {
    bool empty = false,
    bool appearance = false,
    List<AddedOccurrence> additions = const [],
  }) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 24, bottom: 20);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPadding);
    final dir = Directory.systemTemp.createTempSync('v221_');
    Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
      path: '${dir.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
    await t.runAsync(() async {
      final r = await open();
      if (!empty) {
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
                label: '第 1 节',
                startMinute: 480,
                endMinute: 525,
                order: 0,
              ),
            ],
            courses: [Course(id: 'c', fullName: '合成课程', room: '合成教室')],
            additions: additions,
          ),
        );
      }
      await r.savePreferences(
        LocalPreferences(
          optionalSetupStage: appearance
              ? OptionalSetupStage.appearance
              : OptionalSetupStage.done,
          reminderPrompted: true,
        ),
      );
      await r.close();
    });
    addTearDown(() async {
      await t.pumpWidget(const SizedBox.shrink());
      await t.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        dir.deleteSync(recursive: true);
      });
    });
    return open;
  }

  testWidgets('calendar starts below back control after scrolling welcome', (
    t,
  ) async {
    final open = await fixture(t, empty: true);
    await t.pumpWidget(TimetableP2App(openRepository: open));
    await waitForUi(t, find.byKey(const Key('setup-entry-csv')));
    await t.ensureVisible(find.byKey(const Key('setup-entry-csv')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('setup-entry-manual')));
    await t.pumpAndSettle();
    final title = find.text('校历时间设置');
    final back = find.byKey(const Key('p2-back-control'));
    expect(
      t.getRect(title).top,
      greaterThanOrEqualTo(t.getRect(back).bottom + 8),
    );
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'appearance selection immediately themes entire setup without saving draft',
    (t) async {
      final open = await fixture(t, appearance: true);
      await t.pumpWidget(TimetableP2App(openRepository: open));
      await waitForUi(t, find.byKey(const Key('setup-appearance-skip')));
      await t.scrollUntilVisible(
        find.byKey(const Key('setup-appearance-dark')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await t.ensureVisible(find.byKey(const Key('setup-appearance-dark')));
      await t.pumpAndSettle();
      await Scrollable.ensureVisible(
        t.element(find.byKey(const Key('setup-appearance-dark'))),
        alignment: .5,
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('setup-appearance-dark')));
      await t.pumpAndSettle();
      final chip = find.byKey(const Key('setup-appearance-dark'));
      expect(Theme.of(t.element(chip)).brightness, Brightness.dark);
      final overlay = find
          .ancestor(
            of: chip,
            matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          )
          .first;
      expect(
        t
            .widget<AnnotatedRegion<SystemUiOverlayStyle>>(overlay)
            .value
            .statusBarIconBrightness,
        Brightness.light,
      );
      await t.ensureVisible(find.byKey(const Key('setup-palette-雾绿')));
      await t.pumpAndSettle();
      await Scrollable.ensureVisible(
        t.element(find.byKey(const Key('setup-palette-雾绿'))),
        alignment: .5,
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('setup-palette-雾绿')));
      await t.pumpAndSettle();
      expect(P2Palette.of(t.element(chip)).seed, p2PalettePresets['雾绿']);
      final prefs = await t.runAsync(() async {
        final r = await open();
        final p = await r.loadPreferences();
        await r.close();
        return p;
      });
      expect(prefs!.appearance, AppAppearance.system);
      expect(t.takeException(), isNull);
    },
  );

  for (final minutes in [2159, 2160, 2161]) {
    testWidgets('featured horizon is exact 36 hours: $minutes minutes', (
      t,
    ) async {
      final now = DateTime(2026, 10, 12, 8);
      final start = now.add(Duration(minutes: minutes));
      final open = await fixture(
        t,
        additions: [
          AddedOccurrence(
            id: 'future',
            courseId: 'c',
            actualDate: CalendarDate(start.year, start.month, start.day),
            startMinute: start.hour * 60 + start.minute,
            endMinute: start.hour * 60 + start.minute + 30,
          ),
        ],
      );
      await t.pumpWidget(TimetableP2App(openRepository: open, now: () => now));
      await waitForUi(t, find.byKey(const Key('p2-home-date')));
      expect(
        find.text('去追逐于无尽的狂野吧'),
        minutes > 2160 ? findsOneWidget : findsNothing,
      );
      expect(
        find.byKey(const Key('p2-card-featured-future')),
        minutes > 2160 ? findsNothing : findsOneWidget,
      );
    });
  }

  testWidgets(
    'today differentiates past/current/future and quote opens sheet',
    (t) async {
      final open = await fixture(
        t,
        additions: [
          for (final (id, start, end) in [
            ('past', 480, 525),
            ('current', 540, 585),
            ('future', 600, 645),
          ])
            AddedOccurrence(
              id: id,
              courseId: 'c',
              actualDate: CalendarDate(2026, 10, 12),
              startMinute: start,
              endMinute: end,
            ),
        ],
      );
      await t.pumpWidget(
        TimetableP2App(
          openRepository: open,
          now: () => DateTime(2026, 10, 12, 9, 10),
        ),
      );
      await waitForUi(t, find.byKey(const Key('p2-home-date')));
      await t.ensureVisible(find.byKey(const Key('p2-timeline-past')));
      await t.pumpAndSettle();
      expect(find.text('已结束'), findsOneWidget);
      expect(find.text('上课中'), findsOneWidget);
      await t.ensureVisible(find.byKey(const Key('quote-full-open')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('quote-full-open')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('p2-form-sheet')), findsOneWidget);
      expect(find.byKey(const Key('quote-full-body')), findsOneWidget);
      final history = find.byKey(const Key('quote-history-open'));
      await t.ensureVisible(history);
      await t.pumpAndSettle();
      await Scrollable.ensureVisible(t.element(history), alignment: .5);
      await t.pumpAndSettle();
      await t.tap(history);
      await t.pumpAndSettle();
      final row = find
          .byWidgetPredicate(
            (w) =>
                w is InkWell &&
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith(
                  'quote-history-q',
                ),
          )
          .first;
      await t.ensureVisible(row);
      await t.pumpAndSettle();
      await t.tap(row);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('quote-full-body')), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('p2-form-sheet')), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('p2-form-sheet')), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('ongoing and future courses precede ended group at page bottom', (
    t,
  ) async {
    final open = await fixture(
      t,
      additions: [
        AddedOccurrence(
          id: 'past',
          courseId: 'c',
          actualDate: CalendarDate(2026, 10, 12),
          startMinute: 540,
          endMinute: 585,
        ),
        AddedOccurrence(
          id: 'current',
          courseId: 'c',
          actualDate: CalendarDate(2026, 10, 12),
          startMinute: 720,
          endMinute: 780,
        ),
        AddedOccurrence(
          id: 'future',
          courseId: 'c',
          actualDate: CalendarDate(2026, 10, 12),
          startMinute: 840,
          endMinute: 900,
        ),
      ],
    );
    var now = DateTime(2026, 10, 12, 12, 30);
    await t.pumpWidget(TimetableP2App(openRepository: open, now: () => now));
    await waitForUi(t, find.byKey(const Key('p2-home-date')));
    await t.pumpAndSettle();
    expect(find.text('接下来的安排'), findsOneWidget);
    expect(find.text('今日安排'), findsNothing);
    final ongoing = find.byKey(const Key('p2-timeline-current'));
    final future = find.byKey(const Key('p2-timeline-future'));
    final past = find.byKey(const Key('p2-timeline-past'));
    expect(t.getTopLeft(ongoing).dy, lessThan(t.getTopLeft(future).dy));
    expect(t.getTopLeft(future).dy, lessThan(t.getTopLeft(past).dy));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    now = DateTime(2026, 10, 12, 15);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('接下来的安排'), findsNothing);
    expect(find.text('上课中'), findsNothing);
    expect(past, findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'home clock updates at start and refreshes ended state on resume',
    (t) async {
      final open = await fixture(
        t,
        additions: [
          AddedOccurrence(
            id: 'clock',
            courseId: 'c',
            actualDate: CalendarDate(2026, 10, 12),
            startMinute: 540,
            endMinute: 585,
          ),
        ],
      );
      var now = DateTime(2026, 10, 12, 8, 59, 50);
      await t.pumpWidget(TimetableP2App(openRepository: open, now: () => now));
      await waitForUi(t, find.byKey(const Key('p2-home-date')));
      expect(find.text('上课中'), findsNothing);
      now = DateTime(2026, 10, 12, 9, 0, 1);
      await t.pump(const Duration(seconds: 11));
      await t.pumpAndSettle();
      expect(find.text('上课中'), findsOneWidget);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = DateTime(2026, 10, 12, 9, 45, 1);
      await t.pump(const Duration(minutes: 46));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(find.text('上课中'), findsNothing);
      expect(find.text('已结束'), findsOneWidget);
      expect(find.text('去追逐于无尽的狂野吧'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
