import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/local_avatar.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_my.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:ruqiclass_p0/profile_background.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets(
    'profile photo has a bounded header and overlapping wallpaper warns before picking',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late P2Store store;
      await tester.runAsync(() async {
        final repo = await SqliteScheduleRepository.open(
          path: inMemoryDatabasePath,
          factory: databaseFactoryFfi,
        );
        await repo.savePreferences(
          const LocalPreferences(
            wallpaperPhoto: 'wallpaper-existing.jpg',
            wallpaperEnabled: true,
            profileBackgroundPhoto: 'wallpaper-profile.jpg',
          ),
        );
        store = P2Store(openRepository: () async => repo);
        await store.load();
      });
      addTearDown(store.dispose);
      var picked = false;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        LocalAvatarStorage.channel,
        (call) async {
          if (call.method == 'directory') return Directory.systemTemp.path;
          if (call.method == 'pick') picked = true;
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          LocalAvatarStorage.channel,
          null,
        ),
      );
      await tester.pumpWidget(MaterialApp(home: P2ProfilePage(store: store)));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('profile-clear-header-background')),
        findsOneWidget,
      );
      expect(
        tester.getSize(find.byType(ProfileBackgroundLayer)).height,
        closeTo(844 * .28, 1),
      );
      await tester.tap(find.byKey(const Key('profile-background-pick')));
      await tester.pumpAndSettle();
      expect(find.text('两种背景将同时显示'), findsOneWidget);
      expect(picked, isFalse);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(store.preferences.profileBackgroundPhoto, 'wallpaper-profile.jpg');
      await tester.runAsync(
        () => store.savePreferences(
          store.preferences.copyWith(clearProfileBackgroundPhoto: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('profile-clear-header-background')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
