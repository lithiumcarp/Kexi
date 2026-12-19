import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_grid.dart';
import 'package:ruqiclass_p0/p2_inputs.dart';
import 'package:ruqiclass_p0/p2_liquid_glass.dart';
import 'package:ruqiclass_p0/p2_primary_header.dart';
import 'package:ruqiclass_p0/p2_week_picker.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'current_week_test.dart' show openWeek;

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets('opening a clock wheel keeps the source form layout stable', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: P2ClockField(label: '时间', value: 480, onChanged: (_) {}),
          ),
        ),
      ),
    );
    final field = find.byKey(const Key('p2-field-时间'));
    final height = t.getSize(field).height;
    await t.tap(find.byKey(const Key('时间-button')));
    await t.pumpAndSettle();
    expect(t.getSize(field).height, closeTo(height, .1));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  });
  testWidgets(
    'an open week panel stays safe after the screen becomes shorter',
    (t) async {
      t.view.physicalSize = const Size(600, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => showP2WeekPicker(
                  context: c,
                  anchor: const Rect.fromLTWH(60, 640, 280, 60),
                  term: TeachingTerm(
                    id: 't',
                    firstMonday: CalendarDate(2026, 10, 5),
                    totalWeeks: 60,
                  ),
                  viewedWeek: 60,
                  currentWeek: 1,
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('打开'));
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(900, 280);
      await t.pumpAndSettle();
      final box = t.getRect(find.byKey(const Key('p2-week-picker-panel')));
      expect(box.top, greaterThanOrEqualTo(12));
      expect(box.bottom, lessThanOrEqualTo(268));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'an existing 24:00 endpoint is preserved when confirming its wheel',
    (t) async {
      int? result;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: P2ClockField(
                label: '结束',
                value: 1440,
                onChanged: (v) => result = v,
              ),
            ),
          ),
        ),
      );
      await t.tap(find.byKey(const Key('结束-button')));
      await t.pumpAndSettle();
      expect(
        t
            .widget<CupertinoPicker>(find.byKey(const Key('clock-hour-结束')))
            .scrollController!
            .selectedItem,
        24,
      );
      await t.ensureVisible(find.byKey(const Key('clock-confirm-结束')));
      await t.tap(find.byKey(const Key('clock-confirm-结束')));
      await t.pumpAndSettle();
      expect(result, 1440);
      expect(t.takeException(), isNull);
    },
  );
  for (final (size, master, liquid, reduced) in [
    (const Size(320, 480), true, true, false),
    (const Size(800, 260), true, false, true),
    (const Size(320, 480), false, true, true),
  ]) {
    testWidgets(
      '2x quick week panel stays safe $size master=$master liquid=$liquid reduced=$reduced',
      (t) async {
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        int? selected;
        await t.pumpWidget(
          MaterialApp(
            builder: (c, child) => P2EffectsScope(
              frostedGlass: master,
              liquidGlass: liquid,
              child: MediaQuery(
                data: MediaQuery.of(c).copyWith(
                  textScaler: TextScaler.linear(2),
                  disableAnimations: reduced,
                  padding: const EdgeInsets.only(top: 24, bottom: 16),
                ),
                child: child!,
              ),
            ),
            home: Scaffold(
              body: Builder(
                builder: (c) => TextButton(
                  onPressed: () async {
                    selected = await showP2WeekPicker(
                      context: c,
                      anchor: const Rect.fromLTWH(35, 120, 200, 60),
                      term: TeachingTerm(
                        id: 't',
                        firstMonday: CalendarDate(2026, 10, 5),
                        totalWeeks: 60,
                      ),
                      viewedWeek: 60,
                      currentWeek: 1,
                    );
                  },
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('打开'));
        await t.pumpAndSettle();
        final box = t.getRect(find.byKey(const Key('p2-week-picker-panel')));
        expect(box.left, greaterThanOrEqualTo(16));
        expect(box.right, lessThanOrEqualTo(size.width - 16));
        expect(box.top, greaterThanOrEqualTo(24));
        expect(box.bottom, lessThanOrEqualTo(size.height - 16));
        expect(
          find.byKey(const Key('week-choice-60')).hitTestable(),
          findsOneWidget,
        );
        if (!master) {
          expect(find.byType(BackdropFilter), findsNothing);
        } else if (!liquid) {
          expect(find.byKey(const Key('p2-liquid-gaussian')), findsOneWidget);
        }
        await t.tap(find.byKey(const Key('week-choice-60')));
        await t.pumpAndSettle();
        expect(selected, 60);
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets('week grid never fades to a blank during a change', (t) async {
    await openWeek(
      t,
      TeachingTerm(
        id: 't',
        firstMonday: CalendarDate(2026, 10, 5),
        totalWeeks: 20,
      ),
      now: () => DateTime(2026, 10, 7),
    );
    await t.tap(find.byKey(const Key('p2-next-week')));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 40));
      expect(find.byType(P2WeekGrid), findsOneWidget);
      expect(
        t
            .widgetList<Opacity>(
              find.ancestor(
                of: find.byType(P2WeekGrid),
                matching: find.byType(Opacity),
              ),
            )
            .every((w) => w.opacity >= .99),
        true,
      );
    }
  });
  test(
    'liquid concentrations keep refraction confined to the same narrow rim',
    () {
      final levels = FrostedGlassLevel.values
          .map(P2LiquidMaterial.forLevel)
          .toList();
      expect(levels.map((v) => v.band).toSet(), {22.0});
      expect(P2LiquidMaterial.bandFor(56), 22.0);
      expect(P2LiquidMaterial.bandFor(40), closeTo(16, .001));
      expect(levels[1].refraction, closeTo(3.5, .01));
    },
  );
  testWidgets(
    'return-to-current moves the grid gradually and retains glass state',
    (t) async {
      await openWeek(
        t,
        TeachingTerm(
          id: 't',
          firstMonday: CalendarDate(2026, 10, 5),
          totalWeeks: 20,
        ),
        now: () => DateTime(2026, 10, 7),
      );
      final glass = find.byWidgetPredicate(
        (w) =>
            w is P2LiquidGlass && (w.semanticsLabel?.contains('教学周') ?? false),
      );
      final beforeState = t.state(glass);
      final beforeY = t.getTopLeft(find.byType(P2WeekGrid)).dy;
      await t.tap(find.byKey(const Key('p2-next-week')));
      await t.pump();
      expect(t.getTopLeft(find.byType(P2WeekGrid)).dy, closeTo(beforeY, .1));
      expect(t.state(glass), same(beforeState));
      await t.pump(const Duration(milliseconds: 40));
      final middleY = t.getTopLeft(find.byType(P2WeekGrid)).dy;
      await t.pumpAndSettle();
      final finalY = t.getTopLeft(find.byType(P2WeekGrid)).dy;
      expect(middleY, greaterThan(beforeY));
      expect(middleY, lessThan(finalY));
      // An interrupted reversal must return to the original layout, one grid only.
      await t.tap(find.byKey(const Key('p2-return-current-week')));
      await t.pump();
      expect(t.getTopLeft(find.byType(P2WeekGrid)).dy, closeTo(finalY, .1));
      await t.pump(const Duration(milliseconds: 30));
      await t.tap(find.byKey(const Key('p2-next-week')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('p2-return-current-week')));
      await t.pumpAndSettle();
      expect(find.byType(P2WeekGrid), findsOneWidget);
      expect(t.getTopLeft(find.byType(P2WeekGrid)).dy, closeTo(beforeY, .1));
      expect(t.state(glass), same(beforeState));
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'week selector can reach the last week and cancel with system back',
    (t) async {
      await openWeek(
        t,
        TeachingTerm(
          id: 't',
          firstMonday: CalendarDate(2026, 10, 5),
          totalWeeks: 60,
        ),
        now: () => DateTime(2026, 10, 7),
      );
      final opener = find.byKey(const Key('p2-week-picker-button'));
      expect(opener, findsOneWidget);
      await t.tap(opener);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('p2-week-picker-panel')), findsOneWidget);
      final grid = t.widget<GridView>(
        find.byKey(const Key('p2-week-picker-grid')),
      );
      grid.controller!.jumpTo(grid.controller!.position.maxScrollExtent);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('week-choice-60')));
      await t.pumpAndSettle();
      expect(find.text('第 60 / 60 教学周'), findsOneWidget);
      expect(find.byKey(const Key('p2-week-picker-panel')), findsNothing);
      await t.tap(opener);
      await t.pumpAndSettle();
      expect(
        find.byKey(const Key('week-choice-60')).hitTestable(),
        findsOneWidget,
      );
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('第 60 / 60 教学周'), findsOneWidget);
      expect(find.byKey(const Key('p2-nav-1')), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'small title travels up while focusing and down while defocusing',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: P2PrimaryPage(
            index: 0,
            title: '今天',
            onOffset: (_) {},
            child: const Column(
              children: [
                P2PrimaryLargeTitle(child: Text('今天')),
                SizedBox(height: 1200),
              ],
            ),
          ),
        ),
      );
      final c = t
          .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
          .controller!;
      c.jumpTo(30);
      await t.pump();
      final travel = find.byKey(const Key('p2-small-title-travel'));
      expect(travel, findsOneWidget);
      final middle = t.widget<Transform>(travel).transform.storage[13];
      expect(middle, greaterThan(0));
      expect(
        t
            .widget<ImageFiltered>(
              find.byKey(const Key('p2-small-title-depth')),
            )
            .enabled,
        true,
      );
      c.jumpTo(100);
      await t.pump();
      expect(t.widget<Transform>(travel).transform.storage[13], 0);
      c.jumpTo(30);
      await t.pump();
      expect(
        t.widget<Transform>(travel).transform.storage[13],
        closeTo(middle, .001),
      );
      expect(
        t
            .widget<ImageFiltered>(
              find.byKey(const Key('p2-small-title-depth')),
            )
            .enabled,
        true,
      );
    },
  );
  for (final reduced in [false, true]) {
    testWidgets(
      'clock wheel commits exact midnight/end-of-day and cancels, reduced=$reduced',
      (t) async {
        t.view.physicalSize = const Size(320, 800);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        int? result;
        var value = 8 * 60 + 37;
        late StateSetter change;
        await t.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                disableAnimations: reduced,
                textScaler: TextScaler.linear(2),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: StatefulBuilder(
                    builder: (c, s) {
                      change = s;
                      return P2ClockField(
                        label: '时间',
                        value: value,
                        onChanged: (v) => change(() {
                          result = v;
                          value = v;
                        }),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        Future<void> open() async {
          await t.ensureVisible(find.byKey(const Key('时间-button')));
          await t.tap(find.byKey(const Key('时间-button')));
          await t.pumpAndSettle();
        }

        Future<void> choose(int hour, int minute) async {
          t
              .widget<CupertinoPicker>(find.byKey(const Key('clock-hour-时间')))
              .scrollController!
              .jumpToItem(hour);
          t
              .widget<CupertinoPicker>(find.byKey(const Key('clock-minute-时间')))
              .scrollController!
              .jumpToItem(minute);
          await t.pumpAndSettle();
        }

        await open();
        expect(find.byType(CupertinoPicker), findsNWidgets(2));
        expect(find.byType(TextField), findsNothing);
        expect(
          t
              .widget<CupertinoPicker>(find.byKey(const Key('clock-minute-时间')))
              .scrollController!
              .selectedItem,
          37,
        );
        await choose(23, 59);
        expect(result, isNull);
        await t.ensureVisible(find.byKey(const Key('clock-confirm-时间')));
        await t.tap(find.byKey(const Key('clock-confirm-时间')));
        await t.pumpAndSettle();
        expect(result, 1439);
        await open();
        await choose(0, 0);
        await t.ensureVisible(find.byKey(const Key('clock-cancel-时间')));
        await t.tap(find.byKey(const Key('clock-cancel-时间')));
        await t.pumpAndSettle();
        expect(value, 1439);
        await open();
        expect(
          t
              .widget<CupertinoPicker>(find.byKey(const Key('clock-hour-时间')))
              .scrollController!
              .selectedItem,
          23,
        );
        await choose(0, 0);
        await t.ensureVisible(find.byKey(const Key('clock-confirm-时间')));
        await t.tap(find.byKey(const Key('clock-confirm-时间')));
        await t.pumpAndSettle();
        expect(result, 0);
        expect(t.takeException(), isNull);
      },
    );
  }
}
