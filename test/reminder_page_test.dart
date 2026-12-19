import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/r12/step_flow.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/local_reminders.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:ruqiclass_p0/p4_reminder_page.dart';

void main() {
  R12Fold.debugOpenAll = true;
  setUpAll(sqfliteFfiInit);
  testWidgets(
    'an enabled reminder can be switched off even when native status fails',
    (tester) async {
      final folder = Directory.systemTemp.createTempSync('p4_disable_');
      final repo = await tester.runAsync(
        () => SqliteScheduleRepository.open(
          path: '${folder.path}/ruqiclass.db',
          factory: databaseFactoryFfi,
        ),
      );
      await tester.runAsync(
        () => repo!.savePreferences(
          const LocalPreferences(remindersEnabled: true),
        ),
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(LocalReminders.channel, (call) async {
        throw PlatformException(code: 'simulated-native-failure');
      });
      final store = P2Store(openRepository: () async => repo!);
      await tester.runAsync(store.load);
      expect(store.reminderStatus, isNull);
      await tester.pumpWidget(MaterialApp(home: P4ReminderPage(store: store)));
      await tester.pumpAndSettle();
      final preferences = find.byKey(const Key('reminder-preferences-card'));
      final live = find.byKey(const Key('reminder-fold-live'));
      expect(
        tester.getTopLeft(live).dy - tester.getBottomLeft(preferences).dy,
        greaterThanOrEqualTo(12),
      );
      await tester.ensureVisible(find.byKey(const Key('reminders-enabled')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reminders-enabled')));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 120));
      });
      await tester.pumpAndSettle();
      expect(store.preferences.remindersEnabled, false);
      final before = tester.widget<SwitchListTile>(
        find.byKey(const Key('reminders-before')),
      );
      expect(before.value, false);
      expect(before.onChanged, isNull);
      expect(store.preferences.remindBefore, true);
      expect(
        (await tester.runAsync(repo!.loadPreferences))!.remindersEnabled,
        false,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      store.dispose();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 40));
      });
      messenger.setMockMethodCallHandler(LocalReminders.channel, null);
      folder.deleteSync(recursive: true);
    },
  );
  testWidgets(
    'explicit opt-in survives permission denial and narrow large-text page has no overflow',
    (tester) async {
      final folder = Directory.systemTemp.createTempSync('p4_page_');
      var permissionRequests = 0;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(LocalReminders.channel, (call) async {
        if (call.method == 'requestPermission') {
          permissionRequests++;
          return false;
        }
        if (call.method == 'replace' || call.method == 'status') {
          return {
            'supported': true,
            'notificationsAllowed': false,
            'exactAlarmsAllowed': false,
            'sourceValid': true,
            'mode': 'inexact',
            'beforeChannelAllowed': true,
            'endingChannelAllowed': true,
            'afterChannelAllowed': true,
          };
        }
        throw PlatformException(
          code: 'unexpected-method',
          message: call.method,
        );
      });
      final store = P2Store(
        openRepository: () => SqliteScheduleRepository.open(
          path: '${folder.path}/ruqiclass.db',
          factory: databaseFactoryFfi,
        ),
      );
      await tester.runAsync(store.load);
      await tester.binding.setSurfaceSize(const Size(320, 740));
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.5),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: P4ReminderPage(store: store),
        ),
      );
      await tester.pumpAndSettle();
      expect(store.preferences.remindersEnabled, false);
      await tester.ensureVisible(find.byKey(const Key('reminders-enabled')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reminders-enabled')));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 120));
      });
      await tester.pumpAndSettle();
      expect(permissionRequests, 1);
      expect(store.preferences.remindersEnabled, true);
      expect(store.preferences.reminderPrompted, true);
      expect(store.reminderStatus!.notificationsAllowed, false);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      store.dispose();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 40));
      });
      messenger.setMockMethodCallHandler(LocalReminders.channel, null);
      await tester.binding.setSurfaceSize(null);
      folder.deleteSync(recursive: true);
    },
  );
}
