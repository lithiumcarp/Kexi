import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_app.dart';
import 'package:ruqiclass_p0/p2_forms.dart';

import 'p2_flow_test.dart' show waitForUi;

void main() {
  setUpAll(sqfliteFfiInit);
  for (final (width, scale) in [(393.0, 1.0), (360.0, 1.0), (320.0, 1.8)]) {
    testWidgets(
      'last row reaches above nav and outside nav taps reach grid $width/$scale',
      (t) async {
        t.view.physicalSize = Size(width, 850);
        t.view.devicePixelRatio = 1;
        t.view.padding = const FakeViewPadding(top: 24, bottom: 24);
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.view.resetPadding);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final dir = Directory.systemTemp.createTempSync('nav253_');
        late SqliteScheduleRepository repo;
        await t.runAsync(() async {
          repo = await SqliteScheduleRepository.open(
            path: '${dir.path}/schedule.db',
            factory: databaseFactoryFfi,
          );
          await repo.save(
            ScheduleSnapshot(
              term: TeachingTerm(
                id: 't',
                firstMonday: CalendarDate(2026, 10, 19),
                totalWeeks: 19,
              ),
              periods: [
                for (var i = 0; i < 7; i++)
                  PeriodSlot(
                    id: 'p$i',
                    label: '${i + 1}',
                    startMinute: 480 + i * 55,
                    endMinute: 525 + i * 55,
                    order: i,
                  ),
              ],
            ),
          );
          await repo.savePreferences(
            const LocalPreferences(
              frostedGlass: false,
              liquidGlass: false,
              reduceMotion: true,
              quotesEnabled: false,
            ),
          );
        });
        addTearDown(() async {
          await t.pumpWidget(const SizedBox());
          await t.runAsync(() async {
            await repo.close();
            await dir.delete(recursive: true);
          });
        });
        await t.pumpWidget(
          TimetableP2App(
            openRepository: () async => repo,
            now: () => DateTime(2026, 10, 19, 10),
          ),
        );
        await waitForUi(t, find.byKey(const Key('p2-nav-1')));
        await t.tap(find.byKey(const Key('p2-nav-1')));
        await t.pumpAndSettle();
        final scroll = find
            .descendant(
              of: find.byKey(const PageStorageKey<int>(1)),
              matching: find.byType(Scrollable),
            )
            .first;
        await t.drag(scroll, const Offset(0, -3000));
        await t.pumpAndSettle();
        final cell = find.byKey(const Key('p2-empty-1-p6'));
        final cellRect = t.getRect(cell);
        final navRect = t.getRect(find.byKey(const Key('r11-dock')));
        expect(cellRect.bottom, lessThan(navRect.top));
        expect(cellRect.top, greaterThan(24));
        await t.tap(cell);
        await t.pumpAndSettle();
        expect(find.byType(P2MeetingPage), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }
}
