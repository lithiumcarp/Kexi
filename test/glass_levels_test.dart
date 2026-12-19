import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_my.dart';
import 'package:ruqiclass_p0/p2_slider.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_motion.dart';
import 'package:ruqiclass_p0/p2_top_blur.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'old or unrecognized glass levels retain the stored medium selection',
    () {
      final old = const LocalPreferences().toJson()..remove('glassLevel');
      expect(LocalPreferences.fromJson(old).toJson()['glassLevel'], 'medium');
      old['glassLevel'] = 'future-level';
      expect(LocalPreferences.fromJson(old).toJson()['glassLevel'], 'medium');
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'glass levels update live filters and tint in ${brightness.name}',
      (tester) async {
        final filters = <String>[];
        final opacities = <double>[];
        final topFilters = <String>[];
        final topOpacities = <double>[];
        const backdrop = P2LiveBackdrop(
          filterKey: Key('level-modal'),
          animation: AlwaysStoppedAnimation(1),
        );
        for (final level in FrostedGlassLevel.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness),
              home: P2EffectsScope(
                frostedGlass: true,
                glassLevel: level,
                child: const Stack(
                  children: [
                    Positioned.fill(child: backdrop),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 140,
                      child: P2ProgressiveTopBackdrop(fullBlurEnd: 80),
                    ),
                  ],
                ),
              ),
            ),
          );
          final modal = tester.widget<BackdropFilter>(
            find.byKey(const Key('level-modal')),
          );
          expect(modal.enabled, true);
          filters.add(modal.filter.toString());
          opacities.add((modal.child! as ColoredBox).color.a);
          final top = find.descendant(
            of: find.byKey(const Key('p2-top-blur')),
            matching: find.byType(BackdropFilter),
          );
          topFilters.add(
            tester.widget<BackdropFilter>(top.first).filter.toString(),
          );
          final tint =
              tester
                      .widget<DecoratedBox>(
                        find.descendant(
                          of: find.byKey(const Key('p2-top-blur')),
                          matching: find.byType(DecoratedBox),
                        ),
                      )
                      .decoration
                  as BoxDecoration;
          topOpacities.add(tint.gradient!.colors.first.a);
        }
        expect(filters.toSet().length, 3);
        expect(
          filters[1],
          ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10).toString(),
        );
        expect(opacities[0], lessThan(opacities[1]));
        expect(opacities[1], closeTo(.18, .000001));
        expect(opacities[2], greaterThan(opacities[1]));
        expect(topFilters.toSet().length, 3);
        expect(topOpacities[0], lessThan(topOpacities[1]));
        expect(
          topOpacities[1],
          closeTo(brightness == Brightness.dark ? .74 : .66, .000001),
        );
        expect(topOpacities[2], greaterThan(topOpacities[1]));
        expect(topOpacities[2], lessThanOrEqualTo(1));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'glass choices save locally and survive disabling and reopening on narrow large-text settings',
    (tester) async {
      final folder = Directory.systemTemp.createTempSync('glass_levels_');
      Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
        path: '${folder.path}/schedule.db',
        factory: databaseFactoryFfi,
      );
      final store = P2Store(openRepository: open);
      await tester.runAsync(store.load);
      await tester.binding.setSurfaceSize(const Size(320, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.5),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: P2MaterialSettingsPage(store: store),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('高斯模糊浓度')).dx,
        closeTo(
          tester
              .getTopLeft(
                find.descendant(
                  of: find.byKey(const Key('settings-frosted-glass')),
                  matching: find.text('高级材质'),
                ),
              )
              .dx,
          .1,
        ),
      );
      final control = find.byKey(const Key('glass-level-slider'));
      expect(control, findsOneWidget);
      expect(tester.widget<Slider>(control).value, 1);
      expect(tester.widget<Slider>(control).divisions, 2);
      for (final name in ['通透', '标准', '浓郁']) {
        expect(find.widgetWithText(TextButton, name), findsNWidgets(2));
      }

      Future<void> choose(String level, int index) async {
        await Scrollable.ensureVisible(tester.element(control), alignment: .5);
        await tester.pumpAndSettle();
        final previous = store.preferences.toJson()['glassLevel'];
        final rect = tester.getRect(control);
        final current = tester.widget<Slider>(control).value;
        final start = Offset(
          rect.left + 24 + (rect.width - 48) * current / 2,
          rect.center.dy,
        );
        final gesture = await tester.startGesture(start);
        final target = switch (index) {
          0 => rect.centerLeft + const Offset(1, 0),
          1 => rect.center,
          _ => rect.centerRight - const Offset(1, 0),
        };
        for (var step = 1; step <= 4; step++) {
          await gesture.moveTo(Offset.lerp(start, target, step / 4)!);
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(tester.widget<Slider>(control).value, index.toDouble());
        expect(
          store.preferences.toJson()['glassLevel'],
          previous,
          reason: 'drag previews the detent without writing before release',
        );
        expect(store.savingPreferences, false);
        await gesture.up();
        for (var i = 0; i < 50; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
          if (!store.savingPreferences) break;
        }
        await tester.pumpAndSettle();
        expect(store.preferences.toJson()['glassLevel'], level);
        expect(tester.widget<Slider>(control).value, index.toDouble());
      }

      await choose('low', 0);
      await choose('high', 2);
      final sliderGroup = find
          .ancestor(of: control, matching: find.byType(P2Slider))
          .first;
      await tester.tap(
        find.descendant(
          of: sliderGroup,
          matching: find.widgetWithText(TextButton, '通透'),
        ),
      );
      for (var i = 0; i < 50; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        if (!store.savingPreferences) break;
      }
      await tester.pumpAndSettle();
      expect(store.preferences.toJson()['glassLevel'], 'low');
      await choose('medium', 1);
      await choose('high', 2);
      final toggle = find.byKey(const Key('settings-frosted-glass'));
      await Scrollable.ensureVisible(tester.element(toggle), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      for (var i = 0; i < 50; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        if (!store.savingPreferences) break;
      }
      await tester.pumpAndSettle();
      expect(store.preferences.frostedGlass, false);
      expect(control, findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      store.dispose();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.runAsync(() async {
        final reopened = await open();
        final saved = await reopened.loadPreferences();
        expect(saved.frostedGlass, false);
        expect(saved.toJson()['glassLevel'], 'high');
        await reopened.savePreferences(saved.copyWith(frostedGlass: true));
        expect(
          (await reopened.loadPreferences()).toJson()['glassLevel'],
          'high',
        );
        expect((await reopened.load()).revision, 0);
        await reopened.close();
      });
      folder.deleteSync(recursive: true);
    },
  );
}
