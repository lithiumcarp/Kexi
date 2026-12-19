import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_mode_text.dart';
import 'package:ruqiclass_p0/p2_popup.dart';
import 'package:ruqiclass_p0/p2_liquid_glass.dart';
import 'package:ruqiclass_p0/p2_popup_scrim.dart';

void main() {
  testWidgets('scrim animation repaints without rebuilding popup contents', (
    t,
  ) async {
    var builds = 0;
    final motion = AnimationController(
      vsync: t,
      duration: const Duration(milliseconds: 380),
    );
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: P2PopupScrim(
          animation: motion,
          builder: (context, key) {
            builds++;
            return Center(child: SizedBox(key: key, width: 160, height: 120));
          },
        ),
      ),
    );
    final initial = builds;
    motion.forward();
    await t.pump();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 25));
    }
    expect(builds, initial);
    await t.pumpAndSettle();
    await t.pumpWidget(const SizedBox());
    motion.dispose();
    expect(t.takeException(), isNull);
  });
  testWidgets('rolling Gaussian tails feather to transparent at row edges', skip: true, // R12c: superseded by r12c_ai_reasoning_test (per-provider reasoning, unclipped text roll)
 (
    t,
  ) async {
    var text = 'FAST';
    late StateSetter set;
    await t.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, change) {
            set = change;
            return Center(
              child: SizedBox(
                width: 220,
                child: AiModeText(
                  text,
                  perCharacter: true,
                  style: const TextStyle(fontSize: 25, color: Colors.white),
                ),
              ),
            );
          },
        ),
      ),
    );
    set(() => text = 'DEEP');
    await t.pump();
    await t.pump(const Duration(milliseconds: 70));
    final boundary = t.renderObject<RenderRepaintBoundary>(
      find.descendant(
        of: find.byType(AiModeText),
        matching: find.byType(RepaintBoundary),
      ),
    );
    final samples = await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final rgba = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      var edge = 0, inside = 0;
      for (var y = 0; y < image.height; y++) {
        for (var x = 0; x < image.width; x++) {
          final alpha = rgba.getUint8((y * image.width + x) * 4 + 3);
          if (y == 0 || y == image.height - 1) {
            if (alpha > edge) edge = alpha;
          } else if (alpha > inside) {
            inside = alpha;
          }
        }
      }
      image.dispose();
      return (edge: edge, inside: inside);
    });
    expect(samples!.inside, greaterThan(10));
    expect(
      samples.edge,
      lessThanOrEqualTo(3),
      reason: 'the line mask must fade the blur, not slice a bright horizontal edge',
    );
    await t.pumpAndSettle();
    expect(find.text('DEEP'), findsOneWidget);
  });

  testWidgets('entire anchored surface grows from the anchor then settles', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showP2AnchoredPopup<void>(
                context: context,
                anchor: const Rect.fromLTWH(300, 500, 48, 48),
                preferAbove: true,
                label: 'test',
                builder: (_) =>
                    const SizedBox(height: 180, child: Text('panel')),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 35));
    final surface = find.byType(P2LiquidGlass);
    final motion = find.ancestor(
      of: surface,
      matching: find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == 'P2PopupMotion',
      ),
    );
    expect(
      motion,
      findsOneWidget,
      reason: 'the material and outline must participate, not just the text',
    );
    final box = t.renderObject<RenderBox>(surface);
    final early = box.getTransformTo(null).entry(0, 0);
    final filter = t
        .widget<BackdropFilter>(find.byKey(const Key('p2-liquid-gaussian')))
        .filter;
    await t.pump(const Duration(milliseconds: 60));
    expect(
      t
          .widget<BackdropFilter>(find.byKey(const Key('p2-liquid-gaussian')))
          .filter,
      filter,
    );
    await t.pumpAndSettle();
    final settled = box.getTransformTo(null).entry(0, 0);
    expect(early, lessThan(settled));
    expect(settled, closeTo(1, .001));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(surface, findsNothing);
    expect(t.binding.transientCallbackCount, 0);
    expect(t.takeException(), isNull);
  });
}
