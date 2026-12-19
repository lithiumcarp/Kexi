import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_top_blur.dart';
import 'package:ruqiclass_p0/p2_primary_header.dart';

void main() {
  testWidgets('standard uses one constant native blur with an opacity mask', (
    t,
  ) async {
    await t.pumpWidget(
      const MaterialApp(
        home: P2EffectsScope(
          frostedGlass: true,
          gaussianQuality: GaussianQuality.standard,
          child: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: 180,
                child: P2ProgressiveTopBackdrop(fullBlurEnd: 80),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final standard = find.byKey(const Key('p2-top-standard-opacity'));
    expect(standard, findsOneWidget);
    final filters = t
        .widgetList<BackdropFilter>(
          find.descendant(of: standard, matching: find.byType(BackdropFilter)),
        )
        .toList();
    expect(filters, hasLength(1));
    expect(
      filters.single.filter.toString(),
      ui.ImageFilter.blur(
        sigmaX: 12,
        sigmaY: 12,
        tileMode: ui.TileMode.clamp,
      ).toString(),
    );
    final mask = t.widget<ShaderMask>(find.byType(ShaderMask));
    expect(mask.blendMode, BlendMode.dstIn);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'collapsed header has a longer tail while initial title inset stays compact',
    (t) async {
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
            gaussianQuality: GaussianQuality.standard,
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
      final controller = t
          .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
          .controller!;
      controller.jumpTo(130);
      await t.pumpAndSettle();
      final effect = t.widget<P2ProgressiveTopBackdrop>(
        find.byType(P2ProgressiveTopBackdrop),
      );
      final rect = t.getRect(find.byKey(const Key('p2-top-blur')));
      expect(rect.height - effect.fullBlurEnd, greaterThanOrEqualTo(90));
      expect(t.takeException(), isNull);
    },
  );
}
