import 'dart:io';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/reminder_plan.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/local_reminders.dart';
import 'package:ruqiclass_p0/p2_store.dart';

class RecordingReminders extends LocalReminders {
  final plans = <ReminderPlan>[];
  bool fail = false;
  Completer<ReminderStatus>? pending;
  @override
  Future<ReminderStatus> replace(ReminderPlan plan) async {
    plans.add(plan);
    final blocked = pending;
    if (blocked != null) {
      pending = null;
      return blocked.future;
    }
    if (fail) throw StateError('test scheduling failure');
    return const ReminderStatus({'supported': true, 'sourceValid': true});
  }
}

class TailReminders extends LocalReminders {
  int calls = 0;
  Completer<ReminderStatus>? pending;
  @override
  Future<ReminderStatus> replace(ReminderPlan plan) {
    calls++;
    final blocked = pending;
    pending = null;
    return blocked?.future ??
        Future.value(const ReminderStatus({'supported': true}));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  test(
    'refresh arriving in completion callback cannot be lost in drain cleanup',
    () async {
      final folder = Directory.systemTemp.createTempSync('p4_tail_');
      final native = TailReminders();
      final store = P2Store(
        openRepository: () => SqliteScheduleRepository.open(
          path: '${folder.path}/ruqiclass.db',
          factory: databaseFactoryFfi,
        ),
        reminders: native,
      );
      await store.load();
      final count = native.calls;
      final pending = Completer<ReminderStatus>();
      native.pending = pending;
      final initial = store.refreshReminders();
      final followup = pending.future.then((_) => store.refreshReminders());
      pending.complete(const ReminderStatus({'supported': true}));
      await Future.wait([initial, followup]);
      expect(native.calls, count + 2);
      expect(store.syncingReminders, false);
      store.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      folder.deleteSync(recursive: true);
    },
  );
  test(
    'a failed in-flight synchronization drains the newer committed revision',
    () async {
      final folder = Directory.systemTemp.createTempSync('p4_race_');
      final native = RecordingReminders();
      final store = P2Store(
        openRepository: () => SqliteScheduleRepository.open(
          path: '${folder.path}/ruqiclass.db',
          factory: databaseFactoryFfi,
        ),
        reminders: native,
      );
      await store.load();
      final pending = Completer<ReminderStatus>();
      native.pending = pending;
      final refresh = store.refreshReminders();
      final editing = store.apply(
        (s) => ScheduleSnapshot(
          revision: s.revision,
          courses: [Course(id: 'new', fullName: '最新保存')],
        ),
      );
      while (store.snapshot!.revision == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      pending.completeError(StateError('old plan failure'));
      await Future.wait([refresh, editing]);
      expect(native.plans.last.revision, 1);
      expect(store.reminderError, isNull);
      expect(store.syncingReminders, false);
      store.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      folder.deleteSync(recursive: true);
    },
  );
  test('committed revision and preferences synchronize; native failure never rolls back a saved course', () async {
    final folder = Directory.systemTemp.createTempSync('p4_store_');
    final native = RecordingReminders();
    final store = P2Store(
      openRepository: () => SqliteScheduleRepository.open(
        path: '${folder.path}/ruqiclass.db',
        factory: databaseFactoryFfi,
      ),
      reminders: native,
    );
    await store.load();
    expect(native.plans.last.preferences.remindersEnabled, false);
    await store.savePreferences(
      const LocalPreferences(remindersEnabled: true, remindEnding: false),
    );
    expect(native.plans.last.preferences.remindersEnabled, true);
    expect(native.plans.last.toJson()['ending'], false);
    native.fail = true;
    await store.apply(
      (s) => ScheduleSnapshot(
        revision: s.revision,
        courses: [Course(id: 'c', fullName: '实际保存测试')],
      ),
    );
    expect(store.snapshot!.revision, 1);
    expect(store.snapshot!.courses.single.fullName, '实际保存测试');
    expect(store.reminderError, isNotNull);
    native.fail = false;
    await store.refreshReminders();
    expect(native.plans.last.revision, 1);
    expect(store.reminderError, isNull);
    store.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 40));
    folder.deleteSync(recursive: true);
  });
}
