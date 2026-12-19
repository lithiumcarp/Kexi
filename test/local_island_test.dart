import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/r12/step_flow.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/local_reminders.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:ruqiclass_p0/p4_reminder_page.dart';

void main() {
  R12Fold.debugOpenAll = true;
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  test('older native status defaults to local compatibility off', () {
    const status = ReminderStatus({'supported': true});
    expect(status.localIslandEnabled, false);
    expect(status.localIslandSupported, false);
    expect(status.localIslandRecoveryPending, false);
    expect(status.localIslandError, null);
  });

  testWidgets(
    'local mode requires consent, can be disabled, and exposes recovery',
    (tester) async {
      final folder = Directory.systemTemp.createTempSync('island241_');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final changes = <bool>[];
      var enabled = false, supported = true, pending = false;
      var vendor = 'xiaomi';
      var restores = 0;
      Map<String, dynamic> status() => {
        'supported': true,
        'notificationsAllowed': true,
        'exactAlarmsAllowed': true,
        'sourceValid': true,
        'beforeChannelAllowed': true,
        'endingChannelAllowed': true,
        'afterChannelAllowed': true,
        'liveVendor': vendor,
        'localIslandSupported': supported,
        'localIslandEnabled': enabled,
        'localIslandRecoveryPending': pending,
        'localIslandDetail': '本机可尝试本地兼容，实际呈现以手机为准。',
      };
      messenger.setMockMethodCallHandler(LocalReminders.channel, (call) async {
        switch (call.method) {
          case 'setLocalIsland':
            enabled = call.arguments as bool;
            changes.add(enabled);
          case 'restoreLocalIsland':
            pending = false;
            restores++;
        }
        return status();
      });
      final store = P2Store(
        openRepository: () => SqliteScheduleRepository.open(
          path: '${folder.path}/ruqiclass.db',
          factory: databaseFactoryFfi,
        ),
      );
      await tester.runAsync(store.load);
      await tester.binding.setSurfaceSize(const Size(360, 820));
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: P4ReminderPage(store: store),
        ),
      );
      await tester.pumpAndSettle();
      final toggle = find.byKey(const Key('local-island-enabled'));
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
      expect(find.text('开启超级岛实验模式？'), findsOneWidget);
      await tester.tap(find.text('暂不开启'));
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('local-island-confirm')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('local-island-confirm')));
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();
      expect(changes, [true]);
      expect(store.reminderStatus!.localIslandEnabled, true);
      await tester.tap(toggle);
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();
      expect(changes, [true, false]);
      supported = false;
      pending = true;
      await tester.runAsync(store.refreshReminders);
      await tester.pumpAndSettle();
      // R12b: the switch stays tappable and routes to the guide instead.
      expect(tester.widget<SwitchListTile>(toggle).onChanged, isNotNull);
      final restore = find.byKey(const Key('local-island-restore'));
      await tester.ensureVisible(restore);
      await tester.pumpAndSettle();
      await tester.tap(restore);
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();
      expect(restores, 1);
      vendor = 'android';
      await tester.runAsync(store.refreshReminders);
      await tester.pumpAndSettle();
      expect(toggle, findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      store.dispose();
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      messenger.setMockMethodCallHandler(LocalReminders.channel, null);
      await tester.binding.setSurfaceSize(null);
      folder.deleteSync(recursive: true);
    },
  );
}
