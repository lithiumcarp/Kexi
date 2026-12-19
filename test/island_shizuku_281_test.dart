import 'package:flutter/material.dart';

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/local_reminders.dart';
import 'package:ruqiclass_p0/p4_island_setup.dart';

class FakeIsland extends LocalReminders {
  bool installed = false, running = false, authorized = false, pending = false;
  int requests = 0, tests = 0, restores = 0;
  final opened = <String>[];
  @override
  Future<ReminderStatus> status() async => ReminderStatus({
    'liveVendor': 'xiaomi',
    'notificationsAllowed': true,
    'shizukuInstalled': installed,
    'shizukuRunning': running,
    'shizukuAuthorized': authorized,
    'localIslandRecoveryPending': pending,
    'localIslandSupported': authorized,
    'localIslandDetail': authorized ? '可发送演示' : '请按步骤完成授权',
  });
  @override
  Future<void> openSettings(String target) async {
    opened.add(target);
  }

  @override
  Future<bool> requestIslandPermission() async {
    requests++;
    authorized = true;
    return true;
  }

  @override
  Future<bool> testLive() async {
    tests++;
    return true;
  }

  @override
  Future<ReminderStatus> restoreLocalIsland() async {
    restores++;
    pending = false;
    return status();
  }
}

void main() {
  testWidgets(
    'confirmation keeps risk content scrollable at 320dp and double text',
    (t) async {
      t.view.physicalSize = const Size(320, 700);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => confirmIslandMode(context),
                child: const Text('开启'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('开启'));
      await t.pumpAndSettle();
      final scroll = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(Scrollable),
      );
      expect(scroll, findsOneWidget);
      expect(
        t.state<ScrollableState>(scroll).position.maxScrollExtent,
        greaterThan(0),
      );
      await t.drag(scroll, const Offset(0, -600));
      await t.pumpAndSettle();
      expect(
        find.byKey(const Key('local-island-confirm')).hitTestable(),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
      await t.tap(find.text('暂不开启'));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    },
  );
  test('device-specific consent and rollback journal are excluded from every backup route', () {
    for (final entry in {
      'backup_rules.xml': 1,
      'data_extraction_rules.xml': 2,
    }.entries) {
      final xml = File('android/app/src/main/res/xml/${entry.key}')
          .readAsStringSync();
      expect(
        RegExp(
          r'<exclude domain="sharedpref" path="xiaomi_shizuku_island_v2.xml"\s*/>',
        ).allMatches(xml).length,
        entry.value,
      );
    }
  });
  test('legacy native bridge does not invent Shizuku authorization', () {
    const s = ReminderStatus({});
    expect(s.shizukuInstalled, isFalse);
    expect(s.shizukuRunning, isFalse);
    expect(s.shizukuAuthorized, isFalse);
  });
  testWidgets(
    'guide shows official install and startup steps without auto requesting',
    (t) async {
      final r = FakeIsland();
      await t.pumpWidget(MaterialApp(home: P4IslandSetupPage(reminders: r)));
      await t.pumpAndSettle();
      expect(find.text('安装 Shizuku'), findsOneWidget);
      expect(find.text('启动 Shizuku'), findsOneWidget);
      expect(r.requests, 0);
      final download = find.byKey(const Key('island-guide-download'));
      await t.ensureVisible(download);
      await t.tap(download);
      await t.pumpAndSettle();
      expect(r.opened, ['shizukuDownload']);
      await t.scrollUntilVisible(
        find.text('授权课汐'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(find.text('授权课汐'), findsOneWidget);
    },
  );
  testWidgets(
    'authorization is explicit; recovered state refreshes at 320dp double text',
    (t) async {
      t.view.physicalSize = const Size(320, 850);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final r = FakeIsland()
        ..installed = true
        ..running = true;
      await t.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: P4IslandSetupPage(reminders: r),
        ),
      );
      await t.pumpAndSettle();
      final button = find.byKey(const Key('island-guide-authorize'));
      await t.scrollUntilVisible(
        button,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await Scrollable.ensureVisible(t.element(button), alignment: .5);
      await t.pumpAndSettle();
      await t.tap(button);
      await t.pumpAndSettle();
      expect(r.requests, 1);
      expect(find.text('已授权'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
