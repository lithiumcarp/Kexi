import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_palette.dart';
import 'package:ruqiclass_p0/p2_palette_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'current_week_test.dart' show openWeek;

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets(
    'palette preview can cancel and apply preserving other settings',
    (tester) async {
      await openWeek(
        tester,
        TeachingTerm(
          id: 't',
          firstMonday: CalendarDate(2026, 10, 5),
          totalWeeks: 20,
        ),
      );
      await tester.tap(find.byKey(const Key('p2-nav-3')));
      await tester.pumpAndSettle();
      // R11: classic settings live under the 设置 tab's 全部设置 row.
      await tester.scrollUntilVisible(find.byKey(const Key('my-settings')), 200, scrollable: find.byType(Scrollable).at(1));
      await tester.tap(find.byKey(const Key('my-settings')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-visual-haptics')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings-background-palette')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await Scrollable.ensureVisible(
        tester.element(find.byKey(const Key('settings-background-palette'))),
        alignment: .5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-background-palette')));
      await tester.pumpAndSettle();
      final store = tester
          .widget<P2PalettePage>(find.byType(P2PalettePage))
          .store;
      final original = store.preferences.toJson();
      await tester.tap(find.byKey(const Key('palette-preset-雾绿')));
      await tester.pumpAndSettle();
      expect(store.preferences.backgroundSeed, p2DefaultSeed);
      final preview =
          tester
                  .widget<Container>(
                    find.byKey(const Key('palette-preview-light')),
                  )
                  .decoration
              as BoxDecoration;
      expect(
        preview.color,
        P2Palette(
          seed: p2PalettePresets['雾绿']!,
          brightness: Brightness.light,
        ).background,
      );
      await tester.tap(find.byTooltip('返回').first);
      await tester.pumpAndSettle();
      expect(store.preferences.toJson(), original);
      await tester.tap(find.byKey(const Key('settings-background-palette')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('palette-preset-雾绿')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('palette-save')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('palette-save')));
      await tester.pump();
      for (var i = 0; i < 30 && store.savingPreferences; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(
        store.preferences.backgroundSeed,
        p2PalettePresets['雾绿']!.toARGB32(),
      );
      expect(store.preferences.glassLevel.name, original['glassLevel']);
      expect(store.preferences.quoteCadence.name, original['quoteCadence']);
      expect(tester.takeException(), isNull);
    },
  );
}
