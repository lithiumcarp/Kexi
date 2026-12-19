import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_primary_header.dart';

void main() {
  testWidgets(
    'accepted quality footprints stay stable and idle header requests no frames',
    (tester) async {
      final quality = ValueNotifier(GaussianQuality.high);
      addTearDown(quality.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder(
            valueListenable: quality,
            builder: (context, value, _) => P2EffectsScope(
              frostedGlass: true,
              gaussianQuality: value,
              child: P2PrimaryPage(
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
          ),
        ),
      );
      await tester.pumpAndSettle();
      final controller = tester
          .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
          .controller!;
      controller.jumpTo(95);
      await tester.pumpAndSettle();
      final before = tester.getRect(find.byKey(const Key('p2-top-blur')));
      quality.value = GaussianQuality.standard;
      await tester.pumpAndSettle();
      final standard = tester.getRect(find.byKey(const Key('p2-top-blur')));
      // Existing accepted high range is shorter; standard keeps its longer
      // opacity tail. Quality affects overlay bounds, not page layout.
      expect(standard.width, before.width);
      expect(standard.height - before.height, 44);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pump(const Duration(seconds: 10));
      expect(tester.binding.hasScheduledFrame, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 10));
      expect(tester.binding.hasScheduledFrame, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(const Key('p2-top-blur'))), standard);
      expect(tester.takeException(), isNull);
    },
  );
}
