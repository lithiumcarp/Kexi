// R12c custom wallpaper: preference JSON round trip, backward compatibility,
// validation, storage naming/limits, and the background switch.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/local_avatar.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_theme.dart';
import 'package:ruqiclass_p0/p2_palette.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:ruqiclass_p0/r12/wallpaper_layer.dart';
import 'package:ruqiclass_p0/r12/wallpaper_section.dart';

void main() {
  setUpAll(sqfliteFfiInit);
  group('LocalPreferences wallpaper', () {
    test('defaults', () {
      const p = LocalPreferences();
      expect(p.wallpaperPhoto, isNull);
      expect(p.wallpaperBlur, 12);
      expect(p.wallpaperDim, .35);
      expect(p.wallpaperEnabled, isFalse);
      expect(p.showsWallpaper, isFalse);
    });

    test('JSON round trip keeps every wallpaper field', () {
      const p = LocalPreferences(
        wallpaperPhoto: 'wallpaper-123-abc.jpg',
        wallpaperBlur: 22.5,
        wallpaperDim: .6,
        wallpaperEnabled: true,
      );
      final back = LocalPreferences.fromJson(p.toJson());
      expect(back.wallpaperPhoto, 'wallpaper-123-abc.jpg');
      expect(back.wallpaperBlur, 22.5);
      expect(back.wallpaperDim, .6);
      expect(back.wallpaperEnabled, isTrue);
      expect(back.showsWallpaper, isTrue);
      expect(back.toJson(), p.toJson());
    });

    test('records written before R12 load with defaults', () {
      final old = const LocalPreferences(nickname: '旧').toJson()
        ..remove('wallpaperPhoto')
        ..remove('wallpaperBlur')
        ..remove('wallpaperDim')
        ..remove('wallpaperEnabled');
      final p = LocalPreferences.fromJson(old);
      expect(p.nickname, '旧');
      expect(p.wallpaperPhoto, isNull);
      expect(p.wallpaperBlur, LocalPreferences.defaultWallpaperBlur);
      expect(p.wallpaperDim, LocalPreferences.defaultWallpaperDim);
      expect(p.wallpaperEnabled, isFalse);
    });

    test('damaged stored values fall back instead of locking preferences', () {
      final json = const LocalPreferences().toJson()
        ..['wallpaperPhoto'] = '../avatar-1.jpg'
        ..['wallpaperBlur'] = 99
        ..['wallpaperDim'] = 'x';
      final p = LocalPreferences.fromJson(json);
      expect(p.wallpaperPhoto, isNull);
      expect(p.wallpaperBlur, LocalPreferences.maxWallpaperBlur);
      expect(p.wallpaperDim, LocalPreferences.defaultWallpaperDim);
    });

    test('validate rejects bad names and out-of-range values', () {
      for (final bad in [
        const LocalPreferences(wallpaperPhoto: 'avatar-1.jpg'),
        const LocalPreferences(wallpaperPhoto: 'wallpaper-1.png'),
        const LocalPreferences(wallpaperPhoto: 'wallpaper-../x.jpg'),
        const LocalPreferences(wallpaperBlur: 30.1),
        const LocalPreferences(wallpaperBlur: -1),
        const LocalPreferences(wallpaperDim: .81),
        const LocalPreferences(wallpaperDim: double.nan),
      ]) {
        expect(bad.validate, throwsArgumentError);
      }
      const LocalPreferences(
        wallpaperPhoto: 'wallpaper-1-2.jpg',
        wallpaperBlur: 30,
        wallpaperDim: .8,
      ).validate();
    });

    test('copyWith sets and clears the photo', () {
      const p = LocalPreferences(
        wallpaperPhoto: 'wallpaper-1.jpg',
        wallpaperEnabled: true,
      );
      expect(p.copyWith(wallpaperBlur: 4).wallpaperPhoto, 'wallpaper-1.jpg');
      final cleared = p.copyWith(clearWallpaperPhoto: true);
      expect(cleared.wallpaperPhoto, isNull);
      expect(cleared.showsWallpaper, isFalse);
    });
  });

  test(
    'storage writes wallpaper-* up to 3 MB; avatar limit unchanged',
    () async {
      final dir = Directory.systemTemp.createTempSync('r12c_wallpaper_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final storage = LocalAvatarStorage(directory: () async => dir.path);
      final name = await storage.write(
        Uint8List(2 * 1024 * 1024),
        wallpaper: true,
      );
      expect(LocalPreferences.wallpaperNamePattern.hasMatch(name), isTrue);
      expect(await (await storage.file(name)).length(), 2 * 1024 * 1024);
      await expectLater(
        storage.write(Uint8List(3 * 1024 * 1024 + 1), wallpaper: true),
        throwsArgumentError,
      );
      await expectLater(
        storage.write(Uint8List(2 * 1024 * 1024)),
        throwsArgumentError,
      );
      expect(await storage.write(Uint8List(10)), startsWith('avatar-'));
      await storage.remove(name);
      expect(await (await storage.file(name)).exists(), isFalse);
    },
  );

  testWidgets('background is the gradient unless a wallpaper is scoped', (
    t,
  ) async {
    final storage = LocalAvatarStorage(directory: () async => '/nonexistent');
    Widget app(P2Wallpaper? wallpaper) => MaterialApp(
      theme: p2AppTheme(Brightness.light, p2DefaultSeed),
      home: P2WallpaperScope(
        wallpaper: wallpaper,
        child: const P2AppBackground(),
      ),
    );
    await t.pumpWidget(app(null));
    expect(find.byType(P2WallpaperLayer), findsNothing);
    expect(find.byType(P2PaletteGradient), findsOneWidget);

    await t.pumpWidget(
      app(P2Wallpaper(storage: storage, photo: 'wallpaper-1.jpg')),
    );
    await t.pump();
    expect(find.byType(P2WallpaperLayer), findsOneWidget);
    // R12d: blur is baked once into a texture (no live ImageFiltered).
    expect(find.byType(ImageFiltered), findsNothing);
    expect(find.byType(RepaintBoundary), findsWidgets);
    // Scrim uses the palette background at the chosen opacity (light mode).
    final palette = P2Palette.of(t.element(find.byType(P2WallpaperLayer)));
    final scrim = t.widget<ColoredBox>(
      find.descendant(
        of: find.byType(P2WallpaperLayer),
        matching: find.byType(ColoredBox),
      ),
    );
    expect(scrim.color, palette.background.withValues(alpha: .35));
  });

  testWidgets('appearance section offers a photo and previews a course', (
    t,
  ) async {
    final store = P2Store();
    addTearDown(store.dispose);
    await t.pumpWidget(
      MaterialApp(
        theme: p2AppTheme(Brightness.light, p2DefaultSeed),
        home: Scaffold(
          body: SingleChildScrollView(child: R12WallpaperSection(store: store)),
        ),
      ),
    );
    expect(find.text('壁纸'), findsOneWidget);
    expect(find.text('选择图片'), findsOneWidget);
    expect(find.byKey(const Key('wallpaper-preview')), findsOneWidget);
    expect(find.text('高等数学'), findsOneWidget);
    // No photo yet: no sliders, no remove, gradient preview.
    expect(find.byKey(const Key('wallpaper-blur')), findsNothing);
    expect(find.byKey(const Key('wallpaper-remove')), findsNothing);
    expect(find.byType(P2WallpaperLayer), findsNothing);
  });

  testWidgets('sliders preview while dragging and save only on release', (
    t,
  ) async {
    final dir = Directory.systemTemp.createTempSync('r12c_section_');
    final store = P2Store(
      openRepository: () => SqliteScheduleRepository.open(
        path: path.join(dir.path, 'schedule.db'),
        factory: databaseFactoryFfi,
      ),
    );
    await t.runAsync(() async {
      await store.load();
      await store.savePreferences(
        store.preferences.copyWith(
          wallpaperPhoto: 'wallpaper-1.jpg',
          wallpaperEnabled: true,
        ),
      );
    });
    await t.pumpWidget(
      MaterialApp(
        theme: p2AppTheme(Brightness.light, p2DefaultSeed),
        home: Scaffold(
          body: SingleChildScrollView(child: R12WallpaperSection(store: store)),
        ),
      ),
    );
    await t.pump();
    expect(find.text('更换图片'), findsOneWidget);
    expect(find.byKey(const Key('wallpaper-remove')), findsOneWidget);
    double previewSigma() => t
        .widget<P2WallpaperLayer>(
          find.descendant(
            of: find.byKey(const Key('wallpaper-preview')),
            matching: find.byType(P2WallpaperLayer),
          ),
        )
        .wallpaper
        .blur;
    final before = previewSigma();
    final gesture = await t.startGesture(
      t.getCenter(find.byKey(const Key('wallpaper-blur'))),
    );
    await gesture.moveBy(const Offset(120, 0));
    await t.pump();
    expect(previewSigma(), greaterThan(before));
    expect(store.preferences.wallpaperBlur, 12, reason: 'not saved mid-drag');
    await gesture.up();
    for (var i = 0; i < 40 && store.preferences.wallpaperBlur == 12; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump();
    }
    expect(store.preferences.wallpaperBlur, greaterThan(12));
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() async {
      store.dispose();
      dir.deleteSync(recursive: true);
    });
  });
}
