import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_liquid_glass.dart';

void main() {
  testWidgets(
    'refraction allows layout offsets but defers during scale and opacity',
    (tester) async {
      for (final (scale, opacity, expected) in [
        (1.0, 1.0, true),
        (.9, 1.0, false),
        (1.0, .5, false),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.only(left: 37, top: 53),
                child: Opacity(
                  opacity: opacity,
                  child: Transform.scale(
                    scale: scale,
                    child: const P2LiquidGlass(
                      child: SizedBox(width: 100, height: 50),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          p2LiquidAllowsRefraction(
            tester.renderObject(find.byType(P2LiquidGlass)),
          ),
          expected,
        );
      }
    },
  );
  for (final enabled in [false, true]) {
    testWidgets('liquid respects glass=$enabled and preserves taps', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: P2EffectsScope(
            frostedGlass: enabled,
            child: Scaffold(
              body: Center(
                child: P2LiquidGlass(
                  radius: 30,
                  child: TextButton(
                    onPressed: () => taps++,
                    child: const Text('测试操作'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(BackdropFilter),
        enabled ? findsOneWidget : findsNothing,
      );
      await tester.tap(find.text('测试操作'));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('reduced motion liquid press leaves no pending animation', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: P2EffectsScope(
          frostedGlass: true,
          child: Scaffold(
            body: Center(
              child: P2LiquidGlass(
                child: IconButton(
                  tooltip: '返回',
                  onPressed: () {},
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });
}
