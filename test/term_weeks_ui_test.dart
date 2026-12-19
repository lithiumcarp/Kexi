import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_setup.dart';
import 'package:ruqiclass_p0/p2_store.dart';

import 'p2_flow_test.dart' show waitForUi;

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets('school schedule changes total weeks, refreshes and persists', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    late P2Store store;
    late SqliteScheduleRepository repo;
    await t.runAsync(() async {
      repo = await SqliteScheduleRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      await repo.save(
        ScheduleSnapshot(
          term: TeachingTerm(
            id: 't',
            firstMonday: CalendarDate(2026, 9, 28),
            totalWeeks: 20,
          ),
          periods: [
            PeriodSlot(
              id: 's',
              label: '第 1 节',
              startMinute: 480,
              endMinute: 525,
              order: 0,
              session: SchoolSession.morning,
            ),
          ],
        ),
      );
      store = P2Store(openRepository: () async => repo);
      await store.load();
    });
    addTearDown(() async {
      await t.pumpWidget(const SizedBox.shrink());
      store.dispose();
    });
    await t.pumpWidget(MaterialApp(home: P2TimesPage(store: store)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('school-term-weeks-entry')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('term-total-weeks')), '0');
    await t.tap(find.byKey(const Key('term-weeks-save')));
    await t.pumpAndSettle();
    expect(find.text('请填写 1–60 的整数'), findsOneWidget);
    expect(store.snapshot!.term!.totalWeeks, 20);
    await t.enterText(find.byKey(const Key('term-total-weeks')), '24');
    await t.tap(find.byKey(const Key('term-weeks-save')));
    await waitForUi(t, find.byKey(const Key('school-term-weeks-entry')));
    expect(find.text('24 周 · 起始 2026-09-28'), findsOneWidget);
    final saved = await t.runAsync(repo.load);
    expect(saved!.term!.totalWeeks, 24);
    expect(saved.periods.single.id, 's');
    await t.tap(find.byKey(const Key('school-term-weeks-entry')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('第一教学周的周一-button')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('date-2026-09-21')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('term-weeks-save')));
    await t.tap(find.byKey(const Key('term-weeks-save')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('calendar-change-confirm')), findsOneWidget);
    expect(store.snapshot!.term!.firstMonday, CalendarDate(2026, 9, 28));
    await t.tap(find.byKey(const Key('calendar-change-confirm')));
    await waitForUi(t, find.byKey(const Key('school-term-weeks-entry')));
    final updated = await t.runAsync(repo.load);
    expect(updated!.term!.firstMonday, CalendarDate(2026, 9, 21));
    expect(updated.term!.totalWeeks, 24);
    expect(t.takeException(), isNull);
  });
}
