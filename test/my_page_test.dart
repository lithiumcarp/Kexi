import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_app.dart';
import 'package:ruqiclass_p0/p2_my.dart';
import 'package:ruqiclass_p0/local_avatar.dart';
import 'package:ruqiclass_p0/local_storage.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> ready(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump();
    if (finder.evaluate().isNotEmpty) {
      await tester.pumpAndSettle();
      return;
    }
  }
  throw TestFailure('Timed out: $finder');
}

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets('local profile persists and modules preserve course editing', (
    tester,
  ) async {
    final hapticCalls = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          hapticCalls.add(call.arguments);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final folder = Directory.systemTemp.createTempSync('my_page_');
    final dbPath = path.join(folder.path, 'schedule.db');
    var cancelledPick = true;
    final testPhoto = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..drawColor(Colors.blue, BlendMode.src);
      canvas.drawRect(
        const Rect.fromLTWH(40, 0, 40, 40),
        Paint()..color = Colors.red,
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(80, 40);
      try {
        return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
            .asUint8List();
      } finally {
        image.dispose();
        picture.dispose();
      }
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(LocalAvatarStorage.channel, (call) async {
          if (call.method == 'directory') {
            return path.join(folder.path, 'avatars');
          }
          if (call.method == 'pick') {
            return cancelledPick ? null : testPhoto;
          }
          if (call.method == 'crop') {
            expect((call.arguments as Map)['size'], greaterThan(0));
            return (call.arguments as Map)['bytes'];
          }
          throw PlatformException(code: 'unsupported');
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(LocalAvatarStorage.channel, null),
    );
    Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
      path: dbPath,
      factory: databaseFactoryFfi,
    );
    await tester.runAsync(() async {
      final repo = await open();
      await repo.save(
        ScheduleSnapshot(
          term: TeachingTerm(
            id: 'term',
            firstMonday: CalendarDate(2026, 9, 28),
            totalWeeks: 20,
          ),
          periods: [
            PeriodSlot(
              id: 'a',
              label: '第 1 节',
              startMinute: 480,
              endMinute: 525,
              order: 0,
            ),
          ],
          courses: [Course(id: 'c', fullName: '合成测试课程', room: '测试教室')],
          rules: [
            MeetingRule(
              id: 'r',
              courseId: 'c',
              weekday: 1,
              slotId: 'a',
              weeks: WeekPattern.range(1, 20),
            ),
          ],
        ),
      );
      await repo.close();
    });
    await tester.pumpWidget(TimetableP2App(openRepository: open));
    await ready(tester, find.byKey(const Key('p2-nav-3')));
    await tester.tap(find.byKey(const Key('p2-nav-3')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('my-profile')), findsOneWidget);
    final navBefore = tester.getRect(find.byKey(const Key('p2-nav-3')));
    await tester.tap(find.byKey(const Key('my-edit-profile')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profile-pick-photo')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('profile-nickname')), '合成昵称');
    await tester.enterText(
      find.byKey(const Key('profile-signature')),
      '合成个性签名',
    );
    await tester.ensureVisible(find.byKey(const Key('avatar-3')));
    await tester.tap(find.byKey(const Key('avatar-3')));
    await tester.ensureVisible(find.byKey(const Key('profile-save')));
    await tester.tap(find.byKey(const Key('profile-save')));
    await ready(tester, find.text('合成个性签名'));
    await ready(tester, find.byKey(const Key('p2-nav-3')));
    expect(find.text('合成个性签名'), findsOneWidget);
    expect(tester.getRect(find.byKey(const Key('p2-nav-3'))), navBefore);
    await tester.tap(find.byKey(const Key('my-edit-profile')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('profile-nickname')), '不保存的昵称');
    await tester.enterText(
      find.byKey(const Key('profile-signature')),
      '不保存的签名',
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('合成昵称'), findsOneWidget);
    expect(find.text('不保存的昵称'), findsNothing);
    expect(find.text('不保存的签名'), findsNothing);
    expect(find.text('合成个性签名'), findsOneWidget);

    await tester.tap(find.byKey(const Key('my-edit-profile')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('profile-pick-photo')));
    await tester.tap(find.byKey(const Key('profile-pick-photo')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<P2LocalAvatar>(find.byType(P2LocalAvatar).first).preview,
      isNull,
    );
    cancelledPick = false;
    await tester.tap(find.byKey(const Key('profile-pick-photo')));
    await ready(tester, find.byKey(const Key('avatar-crop-viewport')));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      tester.widget<P2LocalAvatar>(find.byType(P2LocalAvatar).first).preview,
      isNull,
    );
    await tester.tap(find.byKey(const Key('profile-pick-photo')));
    await ready(tester, find.byKey(const Key('avatar-crop-viewport')));
    await tester.ensureVisible(find.byKey(const Key('avatar-crop-confirm')));
    await tester.tap(find.byKey(const Key('avatar-crop-confirm')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<P2LocalAvatar>(find.byType(P2LocalAvatar).first).preview,
      isNotNull,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      await tester.runAsync(
        () async => Directory(path.join(folder.path, 'avatars')).exists(),
      ),
      false,
    );
    await tester.ensureVisible(find.byKey(const Key('my-edit-profile')));
    await tester.tap(find.byKey(const Key('my-edit-profile')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('profile-pick-photo')));
    await tester.tap(find.byKey(const Key('profile-pick-photo')));
    await ready(tester, find.byKey(const Key('avatar-crop-viewport')));
    await tester.ensureVisible(find.byKey(const Key('avatar-crop-confirm')));
    await tester.tap(find.byKey(const Key('avatar-crop-confirm')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('profile-save')));
    await tester.tap(find.byKey(const Key('profile-save')));
    await ready(tester, find.byKey(const Key('my-profile')));
    expect(
      tester.widget<P2LocalAvatar>(find.byType(P2LocalAvatar).first).photo,
      isNotNull,
    );

    await tester.scrollUntilVisible(find.byKey(const Key('my-course-management')), 200, scrollable: find.byType(Scrollable).at(1));

    await tester.tap(find.byKey(const Key('my-course-management')));
    await tester.pumpAndSettle();
    expect(find.text('合成测试课程'), findsOneWidget);
    await tester.tap(find.byKey(const Key('manage-course-c')));
    await tester.pumpAndSettle();
    expect(find.text('修改课程基本信息'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('manage-rule-r')), findsNothing);
    await tester.tap(find.byKey(const Key('manage-arrangements-c')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('manage-rule-r')), findsOneWidget);
    await tester.tap(find.byKey(const Key('manage-rule-r')));
    await tester.pumpAndSettle();
    expect(find.text('修改这条安排'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('my-settings')), 200, scrollable: find.byType(Scrollable).at(1));
    await tester.tap(find.byKey(const Key('my-settings')));
    await tester.pumpAndSettle();
    expect(find.text('视觉与触感'), findsOneWidget);
    expect(find.byKey(const Key('settings-visual-haptics')), findsOneWidget);
    expect(find.byKey(const Key('settings-materials')), findsNothing);
    var storageReads = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      LocalStorage.channel,
      (call) async {
        storageReads++;
        expect(call.method, 'read');
        return {
          'appBytes': 1048576,
          'dataBytes': 8192,
          'cacheBytes': 0,
          'courseBytes': 4096,
          'preferencesBytes': 1024,
          'avatarBytes': 0,
          'measuredCacheBytes': 0,
          'estimated': false,
        };
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        LocalStorage.channel,
        null,
      ),
    );
    // This module is lazily built below the expanded visual preferences.
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings-storage')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-storage')));
    await tester.pumpAndSettle();
    expect(find.text('系统统计占用'), findsOneWidget);
    expect(storageReads, 1);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('settings-visual-haptics')),
    );
    await tester.tap(find.byKey(const Key('settings-visual-haptics')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('settings-haptic-feedback')),
    );
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const Key('settings-haptic-feedback')),
          )
          .value,
      true,
    );
    hapticCalls.clear();
    await tester.tap(find.byKey(const Key('settings-haptic-feedback')));
    await ready(
      tester,
      find.byWidgetPredicate(
        (w) =>
            w is SwitchListTile &&
            w.key == const Key('settings-haptic-feedback') &&
            !w.value,
      ),
    );
    expect(hapticCalls, isEmpty);
    await tester.ensureVisible(find.byKey(const Key('settings-materials')));
    await tester.tap(find.byKey(const Key('settings-materials')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('settings-frosted-glass')));
    await tester.tap(find.byKey(const Key('settings-frosted-glass')));
    await ready(tester, find.byKey(const Key('p2-top-opaque')));
    expect(
      find.byWidgetPredicate((w) => w is BackdropFilter && w.enabled),
      findsNothing,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('appearance-dark')));
    await tester.tap(find.byKey(const Key('appearance-dark')));
    await ready(
      tester,
      find.byWidgetPredicate(
        (widget) =>
            widget is ChoiceChip &&
            widget.key == const Key('appearance-dark') &&
            widget.selected,
      ),
    );
    expect(
      Theme.of(tester.element(find.byKey(const Key('appearance-dark'))))
          .brightness,
      Brightness.dark,
    );
    await tester.ensureVisible(find.byKey(const Key('settings-reduce-motion')));
    await tester.tap(find.byKey(const Key('settings-reduce-motion')));
    await ready(
      tester,
      find.byWidgetPredicate(
        (widget) =>
            widget is SwitchListTile &&
            widget.key == const Key('settings-reduce-motion') &&
            widget.value,
      ),
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('my-edit-profile')));
    await tester.tap(find.byKey(const Key('my-edit-profile')));
    await tester.pump(const Duration(milliseconds: 40));
    final avatarHero = find.byWidgetPredicate(
      (widget) => widget is Hero && widget.tag == 'local-profile-avatar',
    );
    expect(avatarHero, findsOneWidget);
    final heroMode = tester.widget<HeroMode>(
      find.ancestor(of: avatarHero, matching: find.byType(HeroMode)).first,
    );
    expect(heroMode.enabled, false);
    expect(
      MediaQuery.disableAnimationsOf(
        tester.element(find.byType(P2LocalAvatar).first),
      ),
      true,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('my-about')));
    await tester.scrollUntilVisible(find.byKey(const Key('my-about')), 200, scrollable: find.byType(Scrollable).at(1));
    await tester.tap(find.byKey(const Key('my-about')));
    await tester.pumpAndSettle();
    expect(find.text('关于课汐'), findsOneWidget);
    expect(find.text('离线使用与隐私'), findsNothing);
    expect(find.text('当前功能'), findsNothing);
    await tester.ensureVisible(find.text('开源许可'));
    await tester.tap(find.text('开源许可'));
    await tester.pumpAndSettle();
    expect(find.text('框架与依赖组件'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpWidget(TimetableP2App(openRepository: open));
    await ready(tester, find.byKey(const Key('p2-nav-3')));
    await tester.tap(find.byKey(const Key('p2-nav-3')));
    await tester.pumpAndSettle();
    expect(find.text('合成昵称'), findsOneWidget);
    expect(hapticCalls, isEmpty);
    expect(
      find.byWidgetPredicate((w) => w is BackdropFilter && w.enabled),
      findsNothing,
    );
    expect(
      Theme.of(tester.element(find.byKey(const Key('my-profile')))).brightness,
      Brightness.dark,
    );
    tester.view.physicalSize = const Size(360, 740);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const Key('my-edit-profile')));
    await tester.tap(find.byKey(const Key('my-edit-profile')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('profile-nickname')),
      '二十四个字以内的合成测试昵称',
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.runAsync(() async => folder.deleteSync(recursive: true));
  });
}
