import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_haptics.dart';
import 'package:ruqiclass_p0/p2_slider.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late P2Haptics haptics;
  late List<Object?> feedback;

  setUp(() {
    feedback = [];
    haptics = P2Haptics();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          feedback.add(call.arguments);
        }
        return null;
      },
    );
  });

  tearDown(() {
    haptics.dispose();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
  });

  testWidgets('thumb shares track painting offset inside padded cards', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              key: const Key('offset-root'),
              width: 600,
              height: 200,
              child: Center(
                child: SizedBox(
                  width: 300,
                  child: P2Slider(value: .5, onChanged: (_) {}),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    // The slider's RepaintBoundary records its own local coordinate space.
    final size = t.getSize(find.byType(Slider));
    final expected = Offset(size.width / 2, size.height / 2);
    expect(
      find.byKey(const Key('offset-root')),
      paints..something((method, args) {
        if (method != #drawCircle || (args[1] as double) < 14) return false;
        return ((args[0] as Offset) - expected).distance < .01;
      }),
    );
  });

  testWidgets('off-center grab reverses detents without stale preview', (
    t,
  ) async {
    double value = 2;
    final commits = <double>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (c, set) => Center(
              child: SizedBox(
                width: 300,
                child: P2Slider(
                  value: value,
                  min: 0,
                  max: 4,
                  divisions: 4,
                  onChanged: (v) => set(() => value = v),
                  onChangeEnd: commits.add,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final rect = t.getRect(find.byType(Slider));
    final span = rect.width - 52;
    final g = await t.startGesture(Offset(rect.center.dx + 12, rect.center.dy));
    await g.moveTo(Offset(rect.left + 26 + span * .65 + 12, rect.center.dy));
    await t.pump();
    expect(value, 3);
    await g.moveTo(Offset(rect.left + 26 + span * .62 + 12, rect.center.dy));
    await t.pump();
    expect(value, 2);
    await g.up();
    await t.pumpAndSettle();
    expect(commits, [2]);
  });

  testWidgets('pointer cancellation restores preview without committing', (
    t,
  ) async {
    double value = 1;
    final commits = <double>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (c, set) => Center(
              child: SizedBox(
                width: 300,
                child: P2Slider(
                  value: value,
                  min: 0,
                  max: 2,
                  divisions: 2,
                  onChanged: (v) => set(() => value = v),
                  onChangeEnd: commits.add,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final rect = t.getRect(find.byType(Slider));
    final g = await t.startGesture(rect.center);
    await g.moveTo(Offset(rect.right - 26, rect.center.dy));
    await t.pump();
    expect(value, 2);
    await g.cancel();
    await t.pumpAndSettle();
    expect(value, 1);
    expect(commits, isEmpty);
    expect(t.binding.transientCallbackCount, 0);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pumpAndSettle();
    expect(
      value,
      2,
      reason: 'cancellation must not disable subsequent keyboard input',
    );
    expect(commits, [2]);
  });

  testWidgets(
    'vertical scroll across a slider does not change or save its value',
    (t) async {
      double value = .5;
      final commits = <double>[];
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (c, set) => ListView(
                children: [
                  const SizedBox(height: 150),
                  P2Slider(
                    value: value,
                    onChanged: (v) => set(() => value = v),
                    onChangeEnd: commits.add,
                  ),
                  const SizedBox(height: 1600),
                ],
              ),
            ),
          ),
        ),
      );
      await t.drag(find.byType(Slider), const Offset(0, -160));
      await t.pumpAndSettle();
      expect(value, .5);
      expect(commits, isEmpty);
      expect(
        t.state<ScrollableState>(find.byType(Scrollable).first).position.pixels,
        greaterThan(0),
      );
    },
  );

  testWidgets(
    'three-stop slider is native, keyboard-safe and respects haptics',
    (tester) async {
      double value = 1;
      Future<void> mount(bool enabled) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P2HapticScope(
              enabled: enabled,
              feedback: haptics,
              child: StatefulBuilder(
                builder: (context, setState) => Center(
                  child: P2Slider(
                    sliderKey: const Key('three-stop'),
                    semanticLabel: '浓度',
                    min: 0,
                    max: 2,
                    divisions: 2,
                    value: value,
                    onChanged: (next) => setState(() => value = next),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await mount(false);
      expect(
        tester.widget<Slider>(find.byKey(const Key('three-stop'))).divisions,
        2,
      );
      var rect = tester.getRect(find.byKey(const Key('three-stop')));
      var gesture = await tester.startGesture(rect.center);
      await gesture.moveTo(Offset(rect.right - 24, rect.center.dy));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(value, 2);
      expect(feedback, isEmpty);

      value = 0;
      await mount(true);
      rect = tester.getRect(find.byKey(const Key('three-stop')));
      gesture = await tester.startGesture(
        Offset(rect.left + 24, rect.center.dy),
      );
      await gesture.moveTo(Offset(rect.right - 24, rect.center.dy));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(value, 2);
      expect(feedback, contains('HapticFeedbackType.selectionClick'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('labels align to detents and tap commits exactly once', (
    tester,
  ) async {
    double value = 1;
    final commits = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Center(
              child: SizedBox(
                width: 300,
                child: P2Slider(
                  value: value,
                  min: 0,
                  max: 2,
                  divisions: 2,
                  sliderKey: const Key('labels'),
                  stopLabels: const ['通透', '标准', '浓郁'],
                  onChanged: (next) => setState(() => value = next),
                  onChangeEnd: commits.add,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final rect = tester.getRect(find.byKey(const Key('labels')));
    for (var i = 0; i < 3; i++) {
      final button = find.widgetWithText(TextButton, ['通透', '标准', '浓郁'][i]);
      final bounds = tester.getRect(button);
      expect(bounds.height, greaterThanOrEqualTo(48));
      expect(
        bounds.center.dx,
        closeTo(rect.left + 26 + (rect.width - 52) * i / 2, .01),
      );
    }
    await tester.tap(find.text('浓郁'));
    await tester.pumpAndSettle();
    expect(value, 2);
    expect(commits, [2]);
    await tester.tap(find.text('通透'));
    await tester.pumpAndSettle();
    expect(value, 0);
    expect(commits, [2, 0]);
  });

  testWidgets(
    'thumb follows finger between discrete values without a position tween',
    (tester) async {
      double value = 0;
      double? committed;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Center(
                child: SizedBox(
                  width: 300,
                  child: P2Slider(
                    value: value,
                    min: 0,
                    max: 2,
                    divisions: 2,
                    sliderKey: const Key('tracking'),
                    onChanged: (next) => setState(() => value = next),
                    onChangeEnd: (next) => committed = next,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final slider = find.byKey(const Key('tracking'));
      final rect = tester.getRect(slider);
      final gesture = await tester.startGesture(
        Offset(rect.left + 26, rect.center.dy),
      );
      await gesture.moveTo(
        Offset(rect.left + 26 + (rect.width - 52) * .37, rect.center.dy),
      );
      await tester.pump();
      final theme = tester.widget<SliderTheme>(
        find.ancestor(of: slider, matching: find.byType(SliderTheme)).first,
      );
      final dynamic thumb = theme.data.thumbShape;
      expect(
        thumb.fraction,
        closeTo(.37, .001),
        reason: 'visual thumb tracks the pointer even between detents',
      );
      expect(value, 1);
      expect(committed, isNull);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(committed, 1);
      final settled = tester.widget<SliderTheme>(
        find.ancestor(of: slider, matching: find.byType(SliderTheme)).first,
      );
      final dynamic settledThumb = settled.data.thumbShape;
      expect(settledThumb.fraction, .5);
    },
  );

  testWidgets(
    'capsule has the approved rail height without backdrop filtering',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: P2Slider(value: .5, onChanged: (_) {})),
        ),
      );
      final slider = find.byType(Slider);
      final theme = tester.widget<SliderTheme>(
        find.ancestor(of: slider, matching: find.byType(SliderTheme)).first,
      );
      expect(theme.data.trackHeight, 52);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'disabled slider and labels expose disabled semantics and ignore input',
    (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: P2Slider(
                value: 1,
                min: 0,
                max: 2,
                divisions: 2,
                semanticLabel: '浓度',
                stopLabels: ['通透', '标准', '浓郁'],
                sliderKey: Key('disabled'),
                onChanged: null,
              ),
            ),
          ),
        ),
      );
      final semantics = tester
          .getSemantics(find.byKey(const Key('disabled')))
          .getSemanticsData();
      expect(semantics.flagsCollection.isEnabled, Tristate.isFalse);
      expect(semantics.hasAction(SemanticsAction.increase), isFalse);
      for (final button in tester.widgetList<TextButton>(
        find.byType(TextButton),
      )) {
        expect(button.onPressed, isNull);
      }
      await tester.tap(find.text('浓郁'));
      await tester.drag(
        find.byKey(const Key('disabled')),
        const Offset(100, 0),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(find.byKey(const Key('disabled'))).value, 1);
      expect(tester.takeException(), isNull);
      handle.dispose();
    },
  );

  testWidgets('opaque and disabled sliders still paint a filled thumb', (
    tester,
  ) async {
    for (final mode in [(false, true), (true, false)]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P2EffectsScope(
              frostedGlass: mode.$1,
              child: Center(
                child: P2Slider(value: .5, onChanged: mode.$2 ? (_) {} : null),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final theme = tester.widget<SliderTheme>(
        find
            .ancestor(
              of: find.byType(Slider),
              matching: find.byType(SliderTheme),
            )
            .first,
      );
      final color = mode.$2
          ? theme.data.thumbColor
          : theme.data.disabledThumbColor;
      expect(
        find.byType(Slider),
        paints..something((method, arguments) {
          if (method != #drawCircle) return false;
          final radius = arguments[1] as double;
          final paint = arguments[2] as Paint;
          return radius >= 14 &&
              paint.style == PaintingStyle.fill &&
              paint.color.toARGB32() == color?.toARGB32();
        }),
      );
    }
  });

  testWidgets(
    'reduced motion keeps material shape still while keyboard can commit',
    (tester) async {
      double value = 1;
      final commits = <double>[];
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Center(
                child: P2Slider(
                  value: value,
                  min: 0,
                  max: 2,
                  divisions: 2,
                  sliderKey: const Key('keyboard'),
                  onChanged: (next) => setState(() => value = next),
                  onChangeEnd: commits.add,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(value, 2);
      expect(commits, [2]);
      final theme = tester.widget<SliderTheme>(
        find
            .ancestor(
              of: find.byKey(const Key('keyboard')),
              matching: find.byType(SliderTheme),
            )
            .first,
      );
      final dynamic thumb = theme.data.thumbShape;
      expect(thumb.press, 0);
      expect(thumb.stretch, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
