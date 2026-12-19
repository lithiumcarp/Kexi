import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/p2_app.dart';

import 'p2_flow_test.dart' show waitForUi;
import 'multiple_timetables_test.dart' show multiSample;

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets(
    'unfinished additional timetable survives restart and can switch back',
    (t) async {
      final dir = Directory.systemTemp.createTempSync('additional_setup_');
      Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
        path: '${dir.path}/ruqiclass.db',
        factory: databaseFactoryFfi,
      );
      await t.runAsync(() async {
        final repo = await open();
        await repo.save(multiSample());
        await repo.createTimetable('blank', '待建立课表');
        await repo.close();
      });
      addTearDown(() async {
        await t.pumpWidget(const SizedBox.shrink());
        await t.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 80));
          dir.deleteSync(recursive: true);
        });
      });
      await t.pumpWidget(TimetableP2App(openRepository: open));
      await waitForUi(t, find.byKey(const Key('setup-switch-timetable')));
      expect(find.text('正在建立：待建立课表'), findsOneWidget);
      await t.tap(find.byKey(const Key('setup-switch-timetable')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const Key('timetable-switch-default')));
      await t.tap(find.byKey(const Key('timetable-switch-default')));
      await waitForUi(t, find.byKey(const Key('home-shiguang')));
      final active = await t.runAsync(() async {
        final repo = await open();
        final state = await repo.loadState();
        await repo.close();
        return state;
      });
      expect(active!.activeId, 'default');
      expect(active.timetables.length, 2);
      expect(active.snapshot.courses.single.fullName, '合成原课程');
      expect(t.takeException(), isNull);
    },
  );
}
