import 'dart:math' as math;

import 'local_preferences.dart';
import 'p2_effects.dart';

/// Coarse and native-resolution working planes in one intermediate texture.
/// The same final filter reconstructs them; backdrop layers never overlap.
class P2TopKernelPlan {
  const P2TopKernelPlan._(
    this.widthPixels,
    this.heightPixels,
    this.fullEnd,
    this.sigma,
    this.lowWidth,
    this.lowHeight,
    this.tailStart,
    this.tailSigma,
    this.prefilter,
  );
  final int widthPixels, heightPixels, lowWidth, lowHeight, tailStart;
  final double fullEnd, sigma, tailSigma;
  final int prefilter;
  factory P2TopKernelPlan.create({
    required double width,
    required double height,
    required double fullEnd,
    required double sigma,
    required double ratio,
    required GaussianQuality quality,
  }) {
    final w = math.max(1, (width * ratio).ceil()),
        h = math.max(1, (height * ratio).ceil());
    final end = (fullEnd * ratio).clamp(0.0, h * .99999);
    final physicalSigma = sigma * ratio;
    final tailSigma = math.min(6 * ratio, physicalSigma * .35);
    var lo = end, hi = h.toDouble();
    for (var i = 0; i < 32; i++) {
      final mid = (lo + hi) * .5;
      if (physicalSigma * p2TopBlurStrength(mid, end, h.toDouble()) >
          tailSigma) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final tailStart = math.max(0, lo.floor());
    final scale = quality == GaussianQuality.high ? .5 : 1 / 3;
    final lh = math.max(1, (h * scale).floor());
    final lw = math.max(1, (w * scale).floor());
    return P2TopKernelPlan._(
      w,
      h,
      end,
      physicalSigma,
      lw,
      lh,
      tailStart,
      tailSigma,
      quality == GaussianQuality.high ? 0 : 1,
    );
  }
  double sigmaAt(double physicalY) =>
      sigma * p2TopBlurStrength(physicalY, fullEnd, heightPixels.toDouble());
  int get haloPixels => (3 * sigma).ceil() + 4;
  int get lowPlaneWidth =>
      ((widthPixels + 2 * haloPixels) * lowWidth / widthPixels).ceil();
  int get lowPlaneHeight =>
      ((heightPixels + 2 * haloPixels) * lowHeight / heightPixels).ceil();
  int get fineSourceRows =>
      heightPixels - tailStart + (3 * sigmaAt(tailStart.toDouble())).ceil() + 6;
  int get packedHeight => lowPlaneHeight + 2 + fineSourceRows + 2;
  bool fitsSource(int width, int height) =>
      lowWidth >= 3 &&
      lowHeight >= 3 &&
      lowPlaneWidth + 2 <= width &&
      packedHeight <= height;
}
