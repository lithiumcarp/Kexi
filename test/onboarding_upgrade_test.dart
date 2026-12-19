import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_app.dart';
import 'package:ruqiclass_p0/p2_optional_setup.dart';
import 'package:ruqiclass_p0/p2_palette.dart';

import 'p2_flow_test.dart' show waitForUi;

void main() {
  setUpAll(sqfliteFfiInit);
  Future<Future<SqliteScheduleRepository> Function()> seed(
    WidgetTester t,
    LocalPreferences p,
  ) async {
    final folder = Directory.systemTemp.createTempSync('onboarding_upgrade_');
    Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
      path: '${folder.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
    await t.runAsync(() async {
      final repo = await open();
      await repo.save(
        ScheduleSnapshot(
          term: TeachingTerm(
            id: 't',
            firstMonday: CalendarDate(2026, 9, 28),
            totalWeeks: 20,
          ),
          periods: [
            PeriodSlot(
              id: 's',
              label: '第 1 节',
              startMinute: 480,
              endMinute: 525,
              order: 0,
            ),
          ],
        ),
      );
      await repo.savePreferences(p);
      await repo.close();
    });
    addTearDown(() async {
      await t.pumpWidget(const SizedBox.shrink());
      await t.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        folder.deleteSync(recursive: true);
      });
    });
    return open;
  }

  Future<LocalPreferences> preferences(
    WidgetTester t,
    Future<SqliteScheduleRepository> Function() open,
  ) async {
    return (await t.runAsync(() async {
      final repo = await open();
      final p = await repo.loadPreferences();
      await repo.close();
      return p;
    }))!;
  }

  testWidgets(
    'appearance saves choices, restart resumes profile, profile persists',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final open = await seed(
        t,
        const LocalPreferences(
          optionalSetupStage: OptionalSetupStage.appearance,
        ),
      );
      await t.pumpWidget(TimetableP2App(openRepository: open));
      await waitForUi(t, find.byKey(const Key('setup-advanced-material')));
      await t.ensureVisible(find.byKey(const Key('setup-advanced-material')));
      await t.tap(find.byKey(const Key('setup-advanced-material')));
      await t.pumpAndSettle();
      expect(
        t
            .widget<SwitchListTile>(find.byKey(const Key('setup-liquid-glass')))
            .onChanged,
        isNull,
      );
      await t.tap(find.byKey(const Key('setup-advanced-material')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const Key('setup-quality-high')));
      await t.tap(find.byKey(const Key('setup-quality-high')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const Key('setup-appearance-dark')));
      await t.tap(find.byKey(const Key('setup-appearance-dark')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const Key('setup-palette-雾绿')));
      await t.tap(find.byKey(const Key('setup-palette-雾绿')));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.byKey(const Key('setup-appearance-save')),
        220,
      );
      await t.tap(find.byKey(const Key('setup-appearance-save')));
      await waitForUi(t, find.byKey(const Key('setup-profile-skip')));
      final p = await preferences(t, open);
      expect(p.gaussianQuality, GaussianQuality.high);
      expect(p.backgroundSeed, p2PalettePresets['雾绿']!.toARGB32());
      expect(p.appearance, AppAppearance.dark);
      expect(p.optionalSetupStage, OptionalSetupStage.profile);
      await t.pumpWidget(const SizedBox.shrink());
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pumpWidget(TimetableP2App(openRepository: open));
      await waitForUi(t, find.byKey(const Key('setup-profile-skip')));
      await t.ensureVisible(find.byKey(const Key('profile-nickname')));
      await t.enterText(find.byKey(const Key('profile-nickname')), '  测试昵称  ');
      await t.ensureVisible(find.byKey(const Key('profile-signature')));
      await t.enterText(find.byKey(const Key('profile-signature')), '测试签名');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.byKey(const Key('profile-save')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(find.byKey(const Key('profile-save')));
      await waitForUi(t, find.byKey(const Key('home-shiguang')));
      final saved = await preferences(t, open);
      expect(saved.nickname, '测试昵称');
      expect(saved.signature, '测试签名');
      expect(saved.optionalSetupStage, OptionalSetupStage.done);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('skip discards draft and old users remain on home', (t) async {
    final open = await seed(
      t,
      const LocalPreferences(optionalSetupStage: OptionalSetupStage.appearance),
    );
    await t.pumpWidget(TimetableP2App(openRepository: open));
    await waitForUi(t, find.byKey(const Key('setup-appearance-skip')));
    await t.scrollUntilVisible(
      find.byKey(const Key('setup-advanced-material')),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await t.ensureVisible(find.byKey(const Key('setup-advanced-material')));
    await t.tap(find.byKey(const Key('setup-advanced-material')));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.byKey(const Key('setup-appearance-skip')),
      -220,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.byKey(const Key('setup-appearance-skip')));
    await waitForUi(t, find.byKey(const Key('setup-profile-skip')));
    await t.tap(find.byKey(const Key('setup-profile-skip')));
    await waitForUi(t, find.byKey(const Key('home-shiguang')));
    expect((await preferences(t, open)).frostedGlass, true);
    await t.pumpWidget(const SizedBox.shrink());
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await t.pumpWidget(TimetableP2App(openRepository: open));
    await waitForUi(t, find.byKey(const Key('home-shiguang')));
    expect(find.byKey(const Key('setup-appearance-skip')), findsNothing);
    expect(find.byKey(const Key('setup-profile-skip')), findsNothing);
  });

  testWidgets(
    'pending CSV resumes before optional appearance, cancellation continues',
    (t) async {
      final open = await seed(
        t,
        const LocalPreferences(
          optionalSetupStage: OptionalSetupStage.appearance,
          setupCsvPending: true,
        ),
      );
      await t.pumpWidget(TimetableP2App(openRepository: open));
      await waitForUi(t, find.byKey(const Key('csv-pick')));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await waitForUi(t, find.byKey(const Key('setup-appearance-skip')));
      expect((await preferences(t, open)).setupCsvPending, false);
    },
  );

  for (final size in [const Size(320, 640), const Size(844, 390)]) {
    testWidgets(
      'appearance preview fits $size with large text and reduced motion',
      (t) async {
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        await t.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: const TextScaler.linear(1.5),
                disableAnimations: true,
              ),
              child: const Scaffold(
                body: SingleChildScrollView(
                  child: P2SetupMaterialPreview(
                    preferences: LocalPreferences(
                      appearance: AppAppearance.dark,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.byKey(const Key('setup-material-preview')), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }
}
