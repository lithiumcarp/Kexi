import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/local_avatar.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_my.dart';
import 'package:ruqiclass_p0/p2_primary_header.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:ruqiclass_p0/p2_top_blur.dart';
import 'package:ruqiclass_p0/profile_background.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'profile_background_clarity_test.dart' show stripedPhoto;

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets('clear cover header becomes progressively frosted on scroll', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: P2EffectsScope(
          frostedGlass: true,
          child: Scaffold(
            body: P2SecondaryTitleRegion(
              title: '个人资料',
              clearBackground: true,
              titleInset: 72,
              child: ListView(
                controller: controller,
                children: const [SizedBox(height: 1600)],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final region = find.byKey(const Key('profile-clear-header-background'));
    expect(region, findsOneWidget);
    expect(
      find.descendant(of: region, matching: find.byType(BackdropFilter)),
      findsNothing,
    );
    controller.jumpTo(45);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: region,
        matching: find.byType(P2ProgressiveTopBackdrop),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: region, matching: find.byType(BackdropFilter)),
      findsWidgets,
    );
    controller.jumpTo(0);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: region, matching: find.byType(BackdropFilter)),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'cover zoom follows top pull, returns, and keeps its fade frame fixed',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final bytes = await stripedPhoto(tester);
      late Directory dir;
      late P2Store store;
      await tester.runAsync(() async {
        dir = await Directory.systemTemp.createTemp('profile-interaction-');
        final repo = await SqliteScheduleRepository.open(
          path: inMemoryDatabasePath,
          factory: databaseFactoryFfi,
        );
        store = P2Store(openRepository: () async => repo);
        await store.load();
      });
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        LocalAvatarStorage.channel,
        (call) async => call.method == 'directory' ? dir.path : null,
      );
      addTearDown(() async {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          LocalAvatarStorage.channel,
          null,
        );
        store.dispose();
        await dir.delete(recursive: true);
      });
      await tester.runAsync(() async {
        final photo = await store.avatarStorage.write(bytes, wallpaper: true);
        await store.savePreferences(
          store.preferences.copyWith(profileBackgroundPhoto: photo),
        );
      });
      await tester.pumpWidget(
        MaterialApp(
          home: P2EffectsScope(
            frostedGlass: true,
            child: P2ProfilePage(store: store),
          ),
        ),
      );
      await tester.runAsync(() async {});
      await tester.pumpAndSettle();
      final image = find.byType(ProfileBackgroundImage);
      final bounds = tester.getRect(image);
      final zoom = find.byKey(const Key('profile-cover-zoom')).first;
      expect(tester.widget<Transform>(zoom).transform.storage[0], 1);
      final gesture = await tester.startGesture(const Offset(180, 210));
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
      await gesture.moveBy(const Offset(0, 180));
      await tester.pump();
      expect(
        tester.widget<Transform>(zoom).transform.storage[0],
        greaterThan(1.02),
      );
      expect(tester.getRect(image), bounds);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        tester.widget<Transform>(zoom).transform.storage[0],
        closeTo(1, .001),
      );
      expect(tester.getRect(image), bounds);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
