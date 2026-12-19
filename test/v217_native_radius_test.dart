import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_top_blur.dart';

void main() {
  for (final height in [121.3, .2, 0.0]) {
    testWidgets('nonoverlapping regions at DPR 2.75 and height $height', (
      t,
    ) async {
      t.view.devicePixelRatio = 2.75;
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: height,
                child: const P2ProgressiveTopBackdrop(fullBlurEnd: 0),
              ),
            ),
          ),
        ),
      );
      final filters = find.descendant(
        of: find.byKey(const Key('p2-top-blur')),
        matching: find.byType(BackdropFilter),
      );
      final rects = filters
          .evaluate()
          .map((e) => t.getRect(find.byWidget(e.widget)))
          .toList();
      expect(rects.length, lessThanOrEqualTo(8));
      if (height == 0) expect(rects, isEmpty);
      for (var i = 0; i < rects.length; i++) {
        expect(rects[i].height, greaterThan(0));
        expect(rects[i].bottom, lessThanOrEqualTo(height + 1 / 2.75));
        if (i > 0) {
          expect(
            rects[i].top,
            greaterThanOrEqualTo(rects[i - 1].bottom - .000001),
          );
        }
      }
      expect(t.takeException(), isNull);
    });
  }
  testWidgets(
    'compatibility regions filter one original backdrop, with distinct sigmas and disjoint clips',
    (t) async {
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: 120,
                child: P2ProgressiveTopBackdrop(fullBlurEnd: 60),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final group = find.descendant(
        of: find.byKey(const Key('p2-top-blur')),
        matching: find.byType(BackdropGroup),
      );
      expect(group, findsOneWidget);
      final filters = find.descendant(
        of: find.byKey(const Key('p2-top-blur')),
        matching: find.byType(BackdropFilter),
      );
      final rendered = filters
          .evaluate()
          .map((e) => e.renderObject as RenderBackdropFilter)
          .toList();
      expect(rendered.length, inInclusiveRange(4, 8));
      expect(rendered.map((r) => r.backdropKey).toSet().length, 1);
      expect(rendered.first.backdropKey, isNotNull);
      expect(
        rendered.map((r) => r.filterConfig.filter.toString()).toSet().length,
        greaterThan(2),
      );
      final rects = filters
          .evaluate()
          .map((e) => t.getRect(find.byWidget(e.widget)))
          .toList();
      for (var i = 1; i < rects.length; i++) {
        expect(rects[i].top, greaterThanOrEqualTo(rects[i - 1].bottom - .001));
      }
      expect(rects.first.top, 0);
      expect(rects.last.bottom, lessThanOrEqualTo(120));
    },
  );
}
