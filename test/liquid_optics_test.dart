import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_liquid_glass.dart';

void main() {
  testWidgets('liquid surface adds directional rim and tracks a local touch', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: const Center(
          child: P2LiquidGlass(child: SizedBox(width: 280, height: 64)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('p2-liquid-optical-rim')), findsOneWidget);
    final gesture = await tester.startGesture(
      tester.getTopLeft(find.byType(P2LiquidGlass)) + const Offset(40, 25),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(find.byKey(const Key('p2-liquid-touch-light')), findsOneWidget);
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('p2-liquid-touch-light')), findsNothing);
    expect(tester.takeException(), isNull);
  });
  for (final (master, liquid) in [
    (true, false),
    (false, true),
    (false, false),
  ]) {
    testWidgets(
      'material master=$master liquid=$liquid selects real Gaussian/opaque fallback',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: P2EffectsScope(
              frostedGlass: master,
              liquidGlass: liquid,
              child: const Center(
                child: P2LiquidGlass(child: SizedBox(width: 280, height: 64)),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byType(BackdropFilter),
          master ? findsOneWidget : findsNothing,
        );
        expect(find.byKey(const Key('p2-liquid-refraction')), findsNothing);
        expect(find.byKey(const Key('p2-liquid-optical-rim')), findsNothing);
        if (master) {
          expect(find.byKey(const Key('p2-liquid-gaussian')), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('selection interruption keeps position and shape continuous', (
    tester,
  ) async {
    var selected = 0;
    late StateSetter change;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            change = setState;
            return Center(
              child: SizedBox(
                width: 330,
                height: 54,
                child: P2GlassNavIndicator(selected: selected),
              ),
            );
          },
        ),
      ),
    );
    change(() => selected = 2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final indicator = find.byKey(const Key('p2-nav-indicator'));
    final before = tester.getRect(indicator);
    expect(before.width, greaterThan(110));
    change(() => selected = 1);
    await tester.pump();
    expect(tester.getRect(indicator).left, closeTo(before.left, .01));
    expect(tester.getRect(indicator).width, closeTo(before.width, .01));
    await tester.pumpAndSettle();
    expect(tester.getRect(indicator).width, closeTo(110, .01));
    expect(tester.binding.transientCallbackCount, 0);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
