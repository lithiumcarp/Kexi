import 'package:flutter/material.dart';
import 'package:ruqiclass_p0/r11/settings_tab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'current_week_test.dart' show openWeek;

void main() {
  setUpAll(sqfliteFfiInit);
  test(
    'legacy glass preferences retain master and default liquid to enabled',
    () {
      final old = const LocalPreferences(
        frostedGlass: false,
        glassLevel: FrostedGlassLevel.high,
      ).toJson()..remove('liquidGlass');
      final loaded = LocalPreferences.fromJson(old);
      expect(loaded.frostedGlass, isFalse);
      expect(loaded.glassLevel, FrostedGlassLevel.high);
      expect(loaded.toJson()['liquidGlass'], isTrue);
      old['liquidGlass'] = false;
      expect(LocalPreferences.fromJson(old).toJson()['liquidGlass'], isFalse);
    },
  );
  testWidgets('advanced material page stores an independent liquid switch', (
    tester,
  ) async {
    await openWeek(
      tester,
      TeachingTerm(
        id: 't',
        firstMonday: CalendarDate(2026, 10, 5),
        totalWeeks: 20,
      ),
      now: () => DateTime(2026, 10, 7, 8),
    );
    await tester.tap(find.byKey(const Key('p2-nav-3')));
    await tester.pumpAndSettle();
    final store = tester.widget<R11SettingsContent>(find.byType(R11SettingsContent)).store;
    Future<void> waitSave() async {
      for (var i = 0; i < 50; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        if (!store.savingPreferences) break;
      }
      await tester.pumpAndSettle();
      expect(store.savingPreferences, isFalse);
    }

    // R11: classic settings live under the 设置 tab's 全部设置 row.

    await tester.scrollUntilVisible(find.byKey(const Key('my-settings')), 200, scrollable: find.byType(Scrollable).at(1));

    await tester.tap(find.byKey(const Key('my-settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-visual-haptics')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('高级材质'));
    final semantics = tester.ensureSemantics();
    try {
      await tester.pump();
      expect(
        tester.getSemantics(find.text('高级材质')).label.split('\n').first,
        '高级材质',
      );
    } finally {
      semantics.dispose();
    }
    await tester.tap(find.text('高级材质'));
    await tester.pumpAndSettle();
    final standard = find.byKey(const Key('gaussian-quality-standard'));
    await Scrollable.ensureVisible(tester.element(standard), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(standard);
    await waitSave();
    expect(store.preferences.gaussianQuality, GaussianQuality.standard);
    expect(store.preferences.glassLevel, FrostedGlassLevel.medium);
    await tester.runAsync(store.retryPreferences);
    await tester.pumpAndSettle();
    expect(store.preferences.gaussianQuality, GaussianQuality.standard);
    final liquidSlider = find.byKey(const Key('liquid-level-slider'));
    await Scrollable.ensureVisible(tester.element(liquidSlider), alignment: .5);
    await tester.pumpAndSettle();
    final rect = tester.getRect(liquidSlider);
    await tester.dragFrom(rect.center, Offset(rect.width / 2 - 24, 0));
    await waitSave();
    expect(store.preferences.liquidLevel, FrostedGlassLevel.high);
    expect(store.preferences.glassLevel, FrostedGlassLevel.medium);
    await tester.runAsync(store.retryPreferences);
    await tester.pumpAndSettle();
    expect(store.preferences.liquidLevel, FrostedGlassLevel.high);
    final liquid = find.byKey(const Key('settings-liquid-glass'));
    await Scrollable.ensureVisible(tester.element(liquid), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(liquid);
    await waitSave();
    expect(store.preferences.frostedGlass, isTrue);
    expect(store.preferences.toJson()['liquidGlass'], isFalse);
    await tester.runAsync(store.retryPreferences);
    await tester.pumpAndSettle();
    expect(store.preferences.toJson()['liquidGlass'], isFalse);
    final master = find.byKey(const Key('settings-frosted-glass'));
    await Scrollable.ensureVisible(tester.element(master), alignment: .5);
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    await tester.tap(master);
    await waitSave();
    expect(tester.widget<SwitchListTile>(liquid).onChanged, isNull);
    expect(store.preferences.toJson()['liquidGlass'], isFalse);
    await Scrollable.ensureVisible(tester.element(master), alignment: .5);
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    await tester.tap(master);
    await waitSave();
    expect(tester.widget<SwitchListTile>(liquid).onChanged, isNotNull);
    expect(store.preferences.liquidLevel, FrostedGlassLevel.high);
    expect(store.preferences.toJson()['liquidGlass'], isFalse);
    expect(tester.takeException(), isNull);
  });
}
