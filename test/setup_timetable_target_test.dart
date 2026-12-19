import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_setup.dart';
import 'package:ruqiclass_p0/p2_store.dart';

import 'multiple_timetables_test.dart' show multiSample;
import 'reminder_store_test.dart' show RecordingReminders;

class SlowSetupStore extends P2Store {
  SlowSetupStore(SqliteScheduleRepository repo)
    : super(openRepository: () async => repo, reminders: RecordingReminders());
  Completer<void>? pending;
  @override
  Future<void> savePreferences(LocalPreferences value) async {
    await pending?.future;
    await super.savePreferences(value);
  }
}

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets(
    'old setup callback cannot clear another timetable after a delayed preference save',
    (t) async {
      final dir = Directory.systemTemp.createTempSync('setup_target_');
      late SlowSetupStore store;
      await t.runAsync(() async {
        final repo = await SqliteScheduleRepository.open(
          path: '${dir.path}/ruqiclass.db',
          factory: databaseFactoryFfi,
        );
        await repo.save(multiSample());
        await repo.createTimetable('blank', '待建立');
        store = SlowSetupStore(repo);
        await store.load();
      });
      addTearDown(() async {
        await t.pumpWidget(const SizedBox.shrink());
        store.dispose();
        await t.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 60));
          dir.deleteSync(recursive: true);
        });
      });
      await t.pumpWidget(
        MaterialApp(home: P2Setup(store: store, isAdditionalTimetable: true)),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('setup-entry-manual')));
      await t.pumpAndSettle();
      // Exercise the real setup callback once its calendar draft exists.
      await t.tap(find.byKey(const Key('第一教学周的周一-button')));
      await t.pumpAndSettle();
      final now = DateTime.now();
      var monday = DateTime(now.year, now.month, 1);
      while (monday.weekday != DateTime.monday) {
        monday = monday.add(const Duration(days: 1));
      }
      final iso = monday.toIso8601String().substring(0, 10);
      await t.tap(find.byKey(Key('date-$iso')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('setup-total-weeks')), '20');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.ensureVisible(find.byKey(const Key('setup-next')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('setup-next')));
      await t.pumpAndSettle();
      final callback = t
          .widget<P2SlotEditor>(find.byType(P2SlotEditor))
          .onConfirm;
      await t.runAsync(() async {
        store.pending = Completer<void>();
        final oldCallback = callback(multiSample().periods);
        await store.switchTimetable('default');
        store.pending!.complete();
        await expectLater(oldCallback, throwsStateError);
      });
      expect(store.activeTimetableId, 'default');
      expect(store.snapshot!.courses.single.fullName, '合成原课程');
      expect(store.snapshot!.rules, hasLength(1));
      expect(t.takeException(), isNull);
    },
  );
}
