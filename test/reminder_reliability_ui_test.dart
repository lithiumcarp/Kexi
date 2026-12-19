import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/r12/step_flow.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/local_reminders.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:ruqiclass_p0/p4_reminder_page.dart';
import 'package:ruqiclass_p0/p4_reminder_check.dart';

void main() {
  R12Fold.debugOpenAll = true;
  setUpAll(sqfliteFfiInit);
  late Directory dir;
  late P2Store store;
  SqliteScheduleRepository? repository;
  bool reviewed = false, enabled = false;
  int delayedCalls = 0, replaceCalls = 0;
  int? pendingAt;
  final calls = <String>[];
  setUp(() {
    dir = Directory.systemTemp.createTempSync('reminder_ui252_');
    reviewed = false;
    enabled = false;
    delayedCalls = 0;
    replaceCalls = 0;
    pendingAt = null;
    calls.clear();
    repository = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(LocalReminders.channel, (call) async {
          calls.add(call.method);
          if (call.method == 'requestPermission') return false;
          if (call.method == 'testDelayed') {
            delayedCalls++;
            pendingAt = DateTime.now()
                .add(const Duration(minutes: 1))
                .millisecondsSinceEpoch;
            return true;
          }
          if (call.method == 'cancelDelayedTest') {
            pendingAt = null;
            return null;
          }
          if (call.method == 'acknowledgeCheck') {
            reviewed = true;
            return null;
          }
          if (call.method.endsWith('Settings')) return null;
          if (call.method == 'diagnostics') {
            return [
              {
                'result': 'test_posted',
                'at': DateTime.now().millisecondsSinceEpoch,
                'planned': DateTime.now().millisecondsSinceEpoch - 1200,
                'detail': '后台测试已提交系统',
              },
            ];
          }
          if (call.method == 'replace') {
            replaceCalls++;
            enabled = (call.arguments as Map)['enabled'] == true;
          }
          return {
            'supported': true,
            'sourceValid': true,
            'notificationsAllowed': true,
            'exactAlarmsAllowed': false,
            'beforeChannelAllowed': true,
            'endingChannelAllowed': true,
            'afterChannelAllowed': true,
            'beforeChannelImportance': 3,
            'endingChannelImportance': 4,
            'afterChannelImportance': 2,
            'manufacturer': 'xiaomi',
            'batteryOptimized': true,
            'checkNeeded': enabled && !reviewed,
            'pendingTestAt': pendingAt ?? 0,
            'registeredWakeCount': 5,
            'liveDetail': '普通课程实时卡片可用',
          };
        });
    store = P2Store(
      openRepository: () async =>
          repository = await SqliteScheduleRepository.open(
            path: '${dir.path}/schedule.db',
            factory: databaseFactoryFfi,
          ),
    );
  });
  tearDown(() async {
    store.dispose();
    await repository?.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(LocalReminders.channel, null);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await dir.delete(recursive: true);
  });
  testWidgets(
    'first enabling opens check and acknowledgement prevents unchanged prompts',
    (t) async {
      await t.runAsync(store.load);
      await t.pumpWidget(MaterialApp(home: P4ReminderPage(store: store)));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const Key('reminders-enabled')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('reminders-enabled')));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pumpAndSettle();
      expect(find.byType(P4ReminderCheckPage), findsOneWidget);
      expect(store.reminderStatus!.checkNeeded, isTrue);
      await t.scrollUntilVisible(
        find.byKey(const Key('reminder-check-done')),
        350,
        scrollable: find.byType(Scrollable).last,
      );
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const Key('reminder-check-done')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const Key('reminder-check-done')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('reminder-check-done')));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pumpAndSettle();
      expect(find.byType(P4ReminderCheckPage), findsNothing);
      expect(calls, contains('acknowledgeCheck'));
      expect(store.reminderStatus!.checkNeeded, isFalse);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'narrow large text check honestly labels manual settings and opens category',
    (t) async {
      t.view.physicalSize = const Size(320, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.runAsync(store.load);
      await t.pumpWidget(
        MaterialApp(
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c)
                .copyWith(textScaler: const TextScaler.linear(1.8)),
            child: child!,
          ),
          home: P4ReminderCheckPage(store: store),
        ),
      );
      await t.pumpAndSettle();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('后台运行 · 需手动确认'),
        350,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('后台运行 · 需手动确认'), findsOneWidget);
      expect(find.textContaining('不能可靠读取厂商自启动'), findsOneWidget);
      expect(find.textContaining('已开启横幅'), findsNothing);
      await t.scrollUntilVisible(
        find.text('课前提醒设置'),
        -200,
        scrollable: find.byType(Scrollable).last,
      );
      await t.tap(find.text('课前提醒设置'));
      await t.pumpAndSettle();
      expect(calls, contains('beforeChannelSettings'));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'delayed test delegates to native and refreshes once without polling',
    (t) async {
      await t.runAsync(store.load);
      await t.pumpWidget(MaterialApp(home: P4ReminderPage(store: store)));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.byKey(const Key('reminders-test-delayed')),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await t.ensureVisible(find.byKey(const Key('reminders-test-delayed')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('reminders-test-delayed')));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pumpAndSettle();
      expect(delayedCalls, 1);
      expect(store.reminderStatus!.pendingTestAt, isNotNull);
      final count = replaceCalls;
      await t.pump(const Duration(seconds: 63));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      expect(replaceCalls, count + 1);
      await t.pump(const Duration(minutes: 5));
      await t.pumpAndSettle();
      expect(replaceCalls, count + 1);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('diagnostics says submitted to system, not that a user saw it', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(home: P4ReminderDiagnosticsPage(reminders: LocalReminders())),
    );
    await t.pumpAndSettle();
    expect(find.text('测试通知已提交系统'), findsOneWidget);
    expect(find.textContaining('不代表用户一定看到了'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
