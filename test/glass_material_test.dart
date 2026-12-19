import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_liquid_glass.dart';

void main() {
  test('rich glass softens more without increasing edge distortion', () {
    final low = P2GlassMaterial.forLevel(FrostedGlassLevel.low);
    final medium = P2GlassMaterial.forLevel(FrostedGlassLevel.medium);
    final high = P2GlassMaterial.forLevel(FrostedGlassLevel.high);
    expect(low.blurScale, lessThan(medium.blurScale));
    expect(high.blurScale, greaterThan(medium.blurScale));
    expect(high.refraction, lessThanOrEqualTo(medium.refraction));
    expect(low.lightOpacity, lessThan(medium.lightOpacity));
    expect(high.lightOpacity, greaterThan(medium.lightOpacity));
    expect(medium.lightOpacity, lessThan(.45));
  });
  test('top preserves the original full blur region and smoothstep tail', () {
    expect(p2TopGlassStrength(0, 50, 100), 1);
    expect(p2TopGlassStrength(100, 50, 100), 0);
    expect(p2TopGlassStrength(45, 50, 100), 1);
    expect(p2TopGlassStrength(50, 50, 100), 1);
    expect(p2TopGlassStrength(75, 50, 100), closeTo(.5, .000001));
    expect(p2TopGlassStrength(99, 50, 100), lessThan(.002));
    var previous = 1.0;
    for (var y = 1; y <= 100; y++) {
      final next = p2TopGlassStrength(y.toDouble(), 50, 100);
      expect(next, inInclusiveRange(0.0, previous));
      previous = next;
    }
    expect(p2TopGlassStrength(0, 0, 0), 0);
  });
  for (final dark in [false, true]) {
    testWidgets(
      'glass center stays lighter than rim, foreground stays clear dark=$dark',
      (tester) async {
        final alphas = <double>[];
        for (final level in FrostedGlassLevel.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(
                brightness: dark ? Brightness.dark : Brightness.light,
              ),
              home: P2EffectsScope(
                frostedGlass: true,
                liquidLevel: level,
                child: const Center(
                  child: P2LiquidGlass(
                    child: SizedBox(
                      width: 180,
                      height: 64,
                      child: Text('导航文字'),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final decoration =
              tester
                      .widget<DecoratedBox>(
                        find.byKey(const Key('p2-liquid-body-tint')),
                      )
                      .decoration
                  as BoxDecoration;
          final colors = decoration.gradient!.colors;
          expect(colors[1].a, lessThan(colors.first.a));
          alphas.add(colors[1].a);
          expect(find.text('导航文字'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
        expect(alphas[0], lessThan(alphas[1]));
        expect(alphas[1], lessThan(alphas[2]));
      },
    );
  }
}
