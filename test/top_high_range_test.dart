import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_primary_header.dart';
import 'package:ruqiclass_p0/p2_top_blur.dart';

void main() {
  for (final quality in GaussianQuality.values) {
    testWidgets('${quality.name} collapsed fade has its own accepted bounds', (
      t,
    ) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      t.view.padding = const FakeViewPadding(top: 24);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPadding);
      await t.pumpWidget(
        MaterialApp(
          home: P2EffectsScope(
            frostedGlass: true,
            gaussianQuality: quality,
            child: P2PrimaryPage(
              index: 0,
              title: '今天',
              onOffset: (_) {},
              child: const Column(
                children: [
                  P2PrimaryLargeTitle(child: Text('今天')),
                  SizedBox(height: 1400),
                ],
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.getRect(find.byKey(const Key('p2-top-blur'))).height, 40);
      final scroll = t
          .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
          .controller!;
      scroll.jumpTo(130);
      await t.pumpAndSettle();
      final effect = t.widget<P2ProgressiveTopBackdrop>(
        find.byType(P2ProgressiveTopBackdrop),
      );
      final bounds = t.getRect(find.byKey(const Key('p2-top-blur')));
      final high = quality == GaussianQuality.high;
      expect(bounds.height, closeTo(high ? 116 : 160, .1));
      expect(effect.fullBlurEnd, closeTo(high ? 74 : 68, .1));
      expect(bounds.height - effect.fullBlurEnd, closeTo(high ? 42 : 92, .1));
      expect(t.takeException(), isNull);
    });
  }
}
