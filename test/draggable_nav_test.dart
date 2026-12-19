import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_draggable_nav.dart';
import 'package:ruqiclass_p0/p2_effects.dart';

void main() {
  testWidgets(
    'page progress follows capsule and interrupted nav drag returns to page position',
    (t) async {
      final page = ValueNotifier<double>(0);
      addTearDown(page.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 330,
                child: P2DraggableNav(
                  selected: 0,
                  pageProgress: page,
                  onSelect: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      final lens = find.byKey(const Key('p2-nav-indicator'));
      final origin = t.getCenter(lens).dx;
      page.value = .5;
      await t.pump();
      expect(t.getCenter(lens).dx, closeTo(origin + 320 / 6, 1));
      page.value = 0;
      await t.pump();
      final gesture = await t.startGesture(t.getCenter(lens));
      await gesture.moveBy(const Offset(25, 0));
      await t.pump();
      await gesture.moveBy(const Offset(150, 0));
      await t.pump();
      await gesture.up();
      await t.pumpAndSettle();
      // A page gesture can cancel the requested nav target and return to page 0.
      expect(t.getCenter(lens).dx, closeTo(origin, 1));
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'expanded end capsule stays within eight dp overhang on narrow screen',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 288,
                  child: P2DraggableNav(selected: 0, onSelect: (_) {}),
                ),
              ),
            ),
          ),
        ),
      );
      final lens = find.byKey(const Key('p2-nav-indicator'));
      final plate = t.getRect(find.byType(P2DraggableNav));
      final gesture = await t.startGesture(t.getCenter(lens));
      await t.pump();
      await t.pump(const Duration(milliseconds: 250));
      await gesture.moveBy(const Offset(-100, 0));
      await t.pump(const Duration(milliseconds: 200));
      expect(t.getRect(lens).left, greaterThanOrEqualTo(plate.left - 8.01));
      expect(t.takeException(), isNull);
      await gesture.cancel();
      await t.pumpAndSettle();
    },
  );
  testWidgets(
    'press expands beyond plate while labels stay native, release rebounds',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 330,
                child: P2DraggableNav(selected: 1, onSelect: (_) {}),
              ),
            ),
          ),
        ),
      );
      final lens = find.byKey(const Key('p2-nav-indicator'));
      final rest = t.getSize(lens);
      final label = t.getRect(find.text('课表'));
      final gesture = await t.startGesture(t.getCenter(lens));
      await t.pump();
      await t.pump(const Duration(milliseconds: 240));
      expect(t.getSize(lens).height, greaterThan(rest.height * 1.23));
      expect(t.getRect(find.text('课表')), label);
      await gesture.up();
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      expect(t.getSize(lens).height, lessThan(rest.height - .5));
      await t.pumpAndSettle();
      expect(t.getSize(lens).height, closeTo(rest.height, .1));
      expect(t.binding.hasScheduledFrame, false);
    },
  );
  testWidgets('background pauses and clears an interrupted direct press', (
    t,
  ) async {
    Widget tree(bool active) => MaterialApp(
      home: TickerMode(
        enabled: active,
        child: Scaffold(
          body: Center(
            child: SizedBox(
              width: 330,
              child: P2DraggableNav(selected: 1, onSelect: (_) {}),
            ),
          ),
        ),
      ),
    );
    await t.pumpWidget(tree(true));
    final lens = find.byKey(const Key('p2-nav-indicator'));
    final height = t.getSize(lens).height;
    final gesture = await t.startGesture(t.getCenter(lens));
    await t.pump();
    await t.pump(const Duration(milliseconds: 240));
    await t.pumpWidget(tree(false));
    expect(t.getSize(lens).height, closeTo(height, .1));
    await gesture.cancel();
    await t.pumpWidget(tree(true));
    await t.pumpAndSettle();
    expect(t.getSize(lens).height, closeTo(height, .1));
  });
  testWidgets('drag follows finger and changes page only on release', (
    t,
  ) async {
    final selections = <int>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 330,
              child: P2DraggableNav(selected: 0, onSelect: selections.add),
            ),
          ),
        ),
      ),
    );
    final capsule = find.byKey(const Key('p2-nav-indicator'));
    final before = t.getCenter(capsule);
    final gesture = await t.startGesture(before);
    await gesture.moveBy(const Offset(25, 0));
    await t.pump(const Duration(milliseconds: 50));
    await gesture.moveBy(const Offset(95, 0));
    await t.pump();
    expect(t.getCenter(capsule).dx, greaterThan(before.dx + 65));
    expect(selections, isEmpty);
    await gesture.up();
    await t.pumpAndSettle();
    expect(selections, [1]);
  });
  testWidgets(
    'cancel returns to selected tab and normal taps remain available',
    (t) async {
      final selections = <int>[];
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 330,
                child: P2DraggableNav(selected: 0, onSelect: selections.add),
              ),
            ),
          ),
        ),
      );
      final capsule = find.byKey(const Key('p2-nav-indicator'));
      final before = t.getCenter(capsule);
      final gesture = await t.startGesture(before);
      await gesture.moveBy(const Offset(140, 0));
      await t.pump();
      await gesture.cancel();
      await t.pumpAndSettle();
      expect(t.getCenter(capsule).dx, closeTo(before.dx, .5));
      expect(selections, isEmpty);
      await t.tap(find.byKey(const Key('p2-nav-2')));
      expect(selections, [2]);
    },
  );
  testWidgets('opaque material and reduced motion preserve drag navigation', (
    t,
  ) async {
    final selections = <int>[];
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: P2EffectsScope(
            frostedGlass: false,
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 330,
                  child: P2DraggableNav(selected: 1, onSelect: selections.add),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final centre = t.getCenter(find.byKey(const Key('p2-nav-indicator')));
    final gesture = await t.startGesture(centre);
    await gesture.moveBy(const Offset(110, 0));
    await gesture.up();
    await t.pumpAndSettle();
    expect(selections, [2]);
    expect(find.byKey(const Key('p2-nav-lens-filter')), findsNothing);
    expect(t.takeException(), isNull);
  });
}
