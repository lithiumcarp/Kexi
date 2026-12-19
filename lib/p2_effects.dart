import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'local_preferences.dart';

/// Surface-specific material profiles. Stored preference names remain unchanged.
class P2GlassMaterial {
  const P2GlassMaterial(
    this.blurScale,
    this.refraction,
    this.lightOpacity,
    this.darkOpacity,
    this.lightTopOpacity,
    this.darkTopOpacity,
    this.rim,
  );
  final double blurScale, refraction, lightOpacity, darkOpacity;
  final double lightTopOpacity, darkTopOpacity, rim;
  static P2GlassMaterial forLevel(FrostedGlassLevel level) => switch (level) {
    FrostedGlassLevel.low => const P2GlassMaterial(
      .65,
      1.6,
      .22,
      .30,
      .44,
      .52,
      .30,
    ),
    FrostedGlassLevel.medium => const P2GlassMaterial(
      1,
      2.8,
      .34,
      .43,
      .66,
      .74,
      .42,
    ),
    FrostedGlassLevel.high => const P2GlassMaterial(
      1.3,
      2.1,
      .50,
      .58,
      .80,
      .86,
      .48,
    ),
  };
}

/// Keep the full-strength region; flatten both derivatives at the fade edges.
double p2TopGlassStrength(double y, double fullBlurEnd, double height) {
  if (height <= 0) return 0;
  final start = fullBlurEnd.clamp(0.0, height * .99999);
  final t = ((y - start) / (height - start)).clamp(0.0, 1.0);
  return (1 - t * t * t * (t * (t * 6 - 15) + 10)).clamp(0.0, 1.0);
}

/// Spread visible Gaussian decay across the whole interval. A geometric
/// radius ramp avoids spending most of the travel at almost maximum blur.
double p2TopBlurStrength(double y, double fullBlurEnd, double height) {
  if (height <= 0) return 0;
  final start = fullBlurEnd.clamp(0.0, height * .99999);
  final t = ((y - start) / (height - start)).clamp(0.0, 1.0);
  if (t <= 0) return 1;
  if (t >= 1) return 0;
  final eased = t * t * (3 - 2 * t);
  return ((math.exp(2.5649493574615367 * (1 - eased)) - 1) / 12).clamp(
    0.0,
    1.0,
  );
}

double p2TopTintStrength(double y, double height) =>
    p2TopGlassStrength(y, 0, height * .90);

/// Presentation preference inherited by the Navigator and every route/overlay.
class P2LiquidMaterial {
  const P2LiquidMaterial(
    this.refraction,
    this.band,
    this.lightOpacity,
    this.darkOpacity,
    this.rim,
  );
  final double refraction, band, lightOpacity, darkOpacity, rim;
  static const bandWidth = 22.0;
  static double bandFor(double shortestSide) =>
      math.min(bandWidth, shortestSide * .40);

  static P2LiquidMaterial forLevel(FrostedGlassLevel level) => switch (level) {
    // Concentration changes the displacement and sheen within the same rim.
    FrostedGlassLevel.low => const P2LiquidMaterial(
      2.35,
      bandWidth,
      .14,
      .22,
      .32,
    ),
    FrostedGlassLevel.medium => const P2LiquidMaterial(
      3.5,
      bandWidth,
      .20,
      .30,
      .46,
    ),
    FrostedGlassLevel.high => const P2LiquidMaterial(
      4.25,
      bandWidth,
      .26,
      .36,
      .61,
    ),
  };
}

/// Viewport-relative shaders require the full, stationary onscreen backdrop.
class P2BackdropSampling extends InheritedWidget {
  const P2BackdropSampling({
    super.key,
    required this.suspended,
    required super.child,
  });

  final bool suspended;

  static bool suspendedOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<P2BackdropSampling>()
          ?.suspended ??
      false;

  @override
  bool updateShouldNotify(P2BackdropSampling oldWidget) =>
      suspended != oldWidget.suspended;
}

/// A moving/composited surface cannot sample its parent scene. Keep this
/// separate from the shader-only suspension used by sheets and scrolling.
class P2BackdropIsolation extends InheritedWidget {
  const P2BackdropIsolation({
    super.key,
    required this.active,
    required super.child,
  });

  final bool active;

  static bool activeOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<P2BackdropIsolation>()
          ?.active ??
      false;

  @override
  bool updateShouldNotify(P2BackdropIsolation oldWidget) =>
      active != oldWidget.active;
}

class P2EffectsScope extends InheritedWidget {
  const P2EffectsScope({
    super.key,
    required this.frostedGlass,
    this.liquidGlass = true,
    this.glassLevel = FrostedGlassLevel.medium,
    this.gaussianQuality = GaussianQuality.high,
    this.liquidLevel = FrostedGlassLevel.medium,
    required super.child,
  });
  final bool frostedGlass;
  final bool liquidGlass;
  final FrostedGlassLevel liquidLevel;
  static P2LiquidMaterial liquidMaterialOf(BuildContext context) =>
      P2LiquidMaterial.forLevel(
        context
                .dependOnInheritedWidgetOfExactType<P2EffectsScope>()
                ?.liquidLevel ??
            FrostedGlassLevel.medium,
      );
  static bool liquidEnabledOf(BuildContext context) =>
      enabledOf(context) &&
      (context
              .dependOnInheritedWidgetOfExactType<P2EffectsScope>()
              ?.liquidGlass ??
          true);
  final FrostedGlassLevel glassLevel;
  final GaussianQuality gaussianQuality;
  static GaussianQuality qualityOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<P2EffectsScope>()
          ?.gaussianQuality ??
      GaussianQuality.high;
  static P2GlassMaterial materialOf(BuildContext context) =>
      P2GlassMaterial.forLevel(levelOf(context));
  static FrostedGlassLevel levelOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<P2EffectsScope>()
          ?.glassLevel ??
      FrostedGlassLevel.medium;
  static double sigmaOf(BuildContext context, double base) =>
      base * levelOf(context).blurScale;
  static double opacityOf(BuildContext context, double base) =>
      (base * levelOf(context).opacityScale).clamp(0.0, 1.0);
  static bool enabledOf(BuildContext context) =>
      !P2BackdropIsolation.activeOf(context) &&
      (context
              .dependOnInheritedWidgetOfExactType<P2EffectsScope>()
              ?.frostedGlass ??
          true);
  @override
  bool updateShouldNotify(P2EffectsScope oldWidget) =>
      frostedGlass != oldWidget.frostedGlass ||
      liquidGlass != oldWidget.liquidGlass ||
      liquidLevel != oldWidget.liquidLevel ||
      glassLevel != oldWidget.glassLevel ||
      gaussianQuality != oldWidget.gaussianQuality;
}
