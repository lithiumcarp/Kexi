import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_top_blur.dart';
import 'package:ruqiclass_p0/p2_primary_header.dart';

void main() {
  testWidgets(
    'tint fades early while Gaussian remains and compatibility radius decreases monotonically',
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
      final tint =
          t
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: find.byKey(const Key('p2-top-blur')),
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      final gradient = tint.gradient! as LinearGradient;
      final middle = gradient.colors[gradient.colors.length ~/ 2].a;
      expect(middle, lessThan(.34));
      final filters = t
          .widgetList<BackdropFilter>(
            find.descendant(
              of: find.byKey(const Key('p2-top-blur')),
              matching: find.byType(BackdropFilter),
            ),
          )
          .toList();
      expect(filters.length, lessThanOrEqualTo(8));
      final sigma = filters
          .map(
            (f) => double.parse(
              RegExp(r'blur\(([^,]+)')
                  .firstMatch(f.filter.toString())!
                  .group(1)!,
            ),
          )
          .toList();
      expect(sigma.first, greaterThan(10));
      for (var i = 1; i < sigma.length; i++) {
        expect(sigma[i], lessThanOrEqualTo(sigma[i - 1]));
        expect((sigma[i - 1] - sigma[i]).abs(), lessThan(6.5));
      }
      expect(gradient.colors.last.a, 0);
    },
  );
  testWidgets(
    'small title takes over readably before large title has fully faded',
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
      final scroll = t
          .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
          .controller!;
      scroll.jumpTo(30);
      await t.pump();
      final small = t
          .widget<Opacity>(find.byKey(const Key('p2-small-title-opacity')))
          .opacity;
      final large = t
          .widget<Opacity>(find.byKey(const Key('p2-large-title-opacity')))
          .opacity;
      expect(small, greaterThan(.55));
      expect(large, inExclusiveRange(0, 1));
      expect(
        t
            .widget<ImageFiltered>(
              find.byKey(const Key('p2-small-title-depth')),
            )
            .enabled,
        true,
      );
      scroll.jumpTo(100);
      await t.pump();
      expect(
        t
            .widget<Opacity>(find.byKey(const Key('p2-small-title-opacity')))
            .opacity,
        1,
      );
      scroll.jumpTo(0);
      await t.pump();
      expect(
        t
            .widget<Opacity>(find.byKey(const Key('p2-large-title-opacity')))
            .opacity,
        1,
      );
      expect(t.takeException(), isNull);
    },
  );
}
