import 'dart:io';

import 'package:flutter/material.dart';
import 'package:ruqiclass_p0/r11/settings_tab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_app.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> settleDatabase(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets(
    'eight consecutive module taps unlock persistent settings and reversible quota bypass',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final folder = Directory.systemTemp.createTempSync(
        'developer_mode_flow_',
      );
      Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
        path: '${folder.path}/schedule.db',
        factory: databaseFactoryFfi,
      );
      final now = DateTime(2026, 10, 5, 10);
      await tester.runAsync(() async {
        final repo = await open();
        await repo.save(
          ScheduleSnapshot(
            term: TeachingTerm(
              id: 'synthetic-term',
              firstMonday: CalendarDate(2026, 10, 5),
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
          ),
        );
        await repo.savePreferences(
          const LocalPreferences(
            quoteManualDate: '2026-10-05',
            quoteManualCount: 10,
          ),
        );
        await repo.close();
      });
      Future<void> my() async {
        await tester.tap(find.byKey(const Key('p2-nav-3')));
        await tester.pumpAndSettle();
      }

      Future<void> about() async {
        await tester.ensureVisible(find.byKey(const Key('my-about')));
        await tester.tap(find.byKey(const Key('my-about')));
        await tester.pumpAndSettle();
      }

      Future<void> back() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      Future<void> taps(int count) async {
        for (var i = 0; i < count; i++) {
          await tester.tap(find.byKey(const Key('about-app-module')));
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await tester.pumpWidget(
        TimetableP2App(openRepository: open, now: () => now),
      );
      await settleDatabase(tester);
      expect(find.text('明日再换'), findsOneWidget);
      await my();
      final store = tester.widget<R11SettingsContent>(find.byType(R11SettingsContent)).store;
      await about();
      await taps(7);
      expect(store.preferences.toJson()['developerMode'], false);
      await tester.pump(const Duration(seconds: 3));
      await taps(1);
      expect(store.preferences.toJson()['developerMode'], false);
      await back();
      await about();
      await taps(7);
      expect(store.preferences.toJson()['developerMode'], false);
      await taps(1);
      await settleDatabase(tester);
      expect(store.preferences.toJson()['developerMode'], true);
      expect(store.preferences.toJson()['unlimitedQuoteChanges'], false);
      await back();
      await tester.ensureVisible(find.byKey(const Key('my-settings')));
      await tester.tap(find.byKey(const Key('my-settings')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings-developer')),
        350,
      );
      // New settings modules can leave only an edge of the tile visible.
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -160));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-developer')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('developer-unlimited-quotes')));
      await settleDatabase(tester);
      expect(store.preferences.toJson()['unlimitedQuoteChanges'], true);
      await back();
      await back();
      await tester.tap(find.byKey(const Key('p2-nav-0')));
      await tester.pumpAndSettle();
      expect(find.text('明日再换'), findsNothing);
      expect(find.text('∞'), findsOneWidget);
      final prior = store.preferences.quoteId;
      await tester.tap(find.byKey(const Key('quote-next')));
      await settleDatabase(tester);
      expect(store.preferences.quoteId, isNot(prior));
      expect(store.preferences.quoteManualCount, 10);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpWidget(
        TimetableP2App(openRepository: open, now: () => now),
      );
      await settleDatabase(tester);
      expect(find.text('∞'), findsOneWidget);
      await my();
      await tester.ensureVisible(find.byKey(const Key('my-settings')));
      await tester.tap(find.byKey(const Key('my-settings')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings-developer')),
        350,
      );
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -160));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-developer')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('developer-unlimited-quotes')));
      await settleDatabase(tester);
      await back();
      await back();
      await tester.tap(find.byKey(const Key('p2-nav-0')));
      await tester.pumpAndSettle();
      expect(find.text('明日再换'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      folder.deleteSync(recursive: true);
    },
  );
}
