import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_top_kernel.dart';

void main() {
  test(
    'working planes and Gaussian halo fit a normal viewport at every level',
    () {
      for (final ratio in [1.0, 2.75, 4.0]) {
        for (final height in [16.0, 44.0, 153.2, 180.0]) {
          for (final sigma in [7.8, 12.0, 15.6]) {
            for (final quality in GaussianQuality.values) {
              final plan = P2TopKernelPlan.create(
                width: 360,
                height: height,
                fullEnd: height * .25,
                sigma: sigma,
                ratio: ratio,
                quality: quality,
              );
              expect(
                plan.fitsSource((360 * ratio).ceil(), (780 * ratio).ceil()),
                isTrue,
              );
              expect(plan.lowWidth, greaterThan(0));
              expect(plan.lowHeight, greaterThan(0));
            }
          }
        }
      }
    },
  );
  test(
    'tiny intermediate selects dense reconstruction before a plane can invert',
    () {
      final plan = P2TopKernelPlan.create(
        width: 4,
        height: 8,
        fullEnd: 0,
        sigma: 12,
        ratio: 1,
        quality: GaussianQuality.standard,
      );
      expect(plan.fitsSource(4, 8), isFalse);
    },
  );
  test(
    'quality changes work budget while retaining the same radius function',
    () {
      P2TopKernelPlan make(GaussianQuality q) => P2TopKernelPlan.create(
        width: 360,
        height: 160,
        fullEnd: 100,
        sigma: 12,
        ratio: 2.75,
        quality: q,
      );
      final high = make(GaussianQuality.high),
          standard = make(GaussianQuality.standard);
      expect(
        standard.lowWidth * standard.lowHeight,
        lessThan(high.lowWidth * high.lowHeight * .5),
      );
      for (var y = 0.0; y <= 440; y += .25) {
        expect(standard.sigmaAt(y), high.sigmaAt(y));
      }
      expect(high.sigmaAt(440), 0);
      expect(high.sigmaAt(200), 33);
    },
  );
  test('full resolution handoff preserves a decreasing continuous radius', () {
    final p = P2TopKernelPlan.create(
      width: 360,
      height: 180,
      fullEnd: 48,
      sigma: 12,
      ratio: 2.75,
      quality: GaussianQuality.high,
    );
    expect(
      p.sigmaAt(p.tailStart.toDouble()),
      greaterThanOrEqualTo(p.tailSigma),
    );
    expect(p.sigmaAt(p.tailStart + 1), lessThanOrEqualTo(p.tailSigma + .2));
    for (var y = p.tailStart.toDouble(); y < p.heightPixels; y += .1) {
      expect(p.sigmaAt(y + .1), lessThanOrEqualTo(p.sigmaAt(y) + 1e-8));
    }
  });
}
