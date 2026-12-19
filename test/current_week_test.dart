import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_app.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> openWeek(
  WidgetTester tester,
  TeachingTerm term, {
  DateTime Function()? now,
}) async {
  final folder = Directory.systemTemp.createTempSync('current_week_');
  final dbPath = path.join(folder.path, 'schedule.db');
  Future<SqliteScheduleRepository> open() =>
      SqliteScheduleRepository.open(path: dbPath, factory: databaseFactoryFfi);
  await tester.runAsync(() async {
    final repo = await open();
    await repo.save(
      ScheduleSnapshot(
        term: term,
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
    await repo.close();
  });
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      folder.deleteSync(recursive: true);
    });
  });
  await tester.pumpWidget(TimetableP2App(openRepository: open, now: now));
  for (var attempt = 0; attempt < 40; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump();
    if (find.byKey(const Key('p2-nav-1')).evaluate().isNotEmpty) break;
  }
  expect(find.byKey(const Key('p2-nav-1')), findsOneWidget);
  await tester.tap(find.byKey(const Key('p2-nav-1')));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(sqfliteFfiInit);

  for (final (width, scale) in [(390.0, 1.0), (320.0, 2.0)]) {
    testWidgets(
      'week title group and dates center in the pill width=$width scale=$scale',
      (t) async {
        t.view.physicalSize = Size(width, 844);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await openWeek(
          t,
          TeachingTerm(
            id: 'center',
            firstMonday: CalendarDate(2026, 9, 28),
            totalWeeks: 20,
          ),
          now: () => DateTime(2026, 10, 6, 8),
        );
        final pill = find.byKey(const Key('p2-week-picker-button'));
        final group = find
            .ancestor(
              of: find.text('第 2 / 20 教学周'),
              matching: find.byType(Wrap),
            )
            .first;
        expect(t.getCenter(group).dx, closeTo(t.getCenter(pill).dx, .5));
        expect(
          t.getCenter(find.text('10/5 – 10/11')).dx,
          closeTo(t.getCenter(pill).dx, .5),
        );
        expect(t.takeException(), isNull);
      },
    );
  }

  CalendarDate thisMonday() {
    final now = DateTime.now();
    return CalendarDate(now.year, now.month, now.day).addDays(1 - now.weekday);
  }

  testWidgets('current teaching week is distinct from the viewed week', (
    tester,
  ) async {
    await openWeek(
      tester,
      TeachingTerm(
        id: 'term',
        firstMonday: thisMonday().addDays(-7),
        totalWeeks: 20,
      ),
    );
    expect(find.text('本周'), findsOneWidget);
    expect(find.textContaining('第 2 / 20 教学周'), findsOneWidget);
    expect(find.byKey(const Key('p2-current-week')), findsOneWidget);
    final today = DateTime.now().weekday;
    expect(find.byKey(Key('p2-today-column-$today')), findsOneWidget);
    expect(find.byKey(Key('p2-today-header-$today')), findsOneWidget);
    expect(find.byKey(const Key('p2-return-current-week')), findsNothing);

    await tester.tap(find.byKey(const Key('p2-next-week')));
    await tester.pumpAndSettle();
    expect(find.textContaining('第 3 / 20 教学周'), findsOneWidget);
    expect(find.text('本周'), findsNothing);
    expect(find.byKey(const Key('p2-current-week')), findsNothing);
    expect(find.byKey(Key('p2-today-column-$today')), findsNothing);
    expect(find.byKey(Key('p2-today-header-$today')), findsNothing);
    expect(find.text('当前第 2 周 · 回到本周'), findsOneWidget);

    await tester.tap(find.byKey(const Key('p2-return-current-week')));
    await tester.pumpAndSettle();
    expect(find.textContaining('第 2 / 20 教学周'), findsOneWidget);
    expect(find.text('本周'), findsOneWidget);
    expect(find.byKey(const Key('p2-return-current-week')), findsNothing);
    expect(find.byKey(Key('p2-today-column-$today')), findsOneWidget);
    await tester.tap(find.byKey(const Key('p2-nav-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('p2-today-column-$today')), findsNothing);
    expect(find.byKey(const Key('p2-home-date')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('outside term dates never highlight a fabricated current week', (
    tester,
  ) async {
    for (final firstMonday in [
      thisMonday().addDays(7),
      thisMonday().addDays(-14),
    ]) {
      await openWeek(
        tester,
        TeachingTerm(id: 'term', firstMonday: firstMonday, totalWeeks: 1),
      );
      expect(find.text('本周'), findsNothing);
      expect(find.byKey(const Key('p2-current-week')), findsNothing);
      expect(find.byKey(const Key('p2-return-current-week')), findsNothing);
      expect(find.byKey(const Key('p2-today-column-1')), findsNothing);
      expect(find.text('当前不在教学学期'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('midnight and resume refresh without changing the viewed week', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final semantics = tester.ensureSemantics();
    try {
      var clock = DateTime(2026, 10, 4, 23, 59, 59);
      await openWeek(
        tester,
        TeachingTerm(
          id: 'term',
          firstMonday: CalendarDate(2026, 9, 28),
          totalWeeks: 20,
        ),
        now: () => clock,
      );
      expect(find.text('本周'), findsOneWidget);
      expect(find.byKey(const Key('p2-today-column-7')), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(const Key('p2-current-week'))).label,
        contains('本周，第 1 教学周'),
      );
      clock = DateTime(2026, 10, 5, 0, 0, 2);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('本周'), findsNothing);
      expect(find.byKey(const Key('p2-today-column-7')), findsNothing);
      expect(find.textContaining('第 1 / 20 教学周'), findsOneWidget);
      expect(find.text('当前第 2 周 · 回到本周'), findsOneWidget);
      await tester.tap(find.byKey(const Key('p2-return-current-week')));
      await tester.pump();
      expect(find.text('本周'), findsOneWidget);
      expect(find.textContaining('第 2 / 20 教学周'), findsOneWidget);
      expect(find.byKey(const Key('p2-today-column-1')), findsOneWidget);
      expect(tester.takeException(), isNull);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      clock = DateTime(2026, 10, 12, 8);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('本周'), findsNothing);
      expect(find.textContaining('第 2 / 20 教学周'), findsOneWidget);
      expect(find.text('当前第 3 周 · 回到本周'), findsOneWidget);
      await tester.tap(find.byKey(const Key('p2-return-current-week')));
      await tester.pump();
      expect(find.textContaining('第 3 / 20 教学周'), findsOneWidget);
      expect(find.text('本周'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });
}
