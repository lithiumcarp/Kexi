import 'package:flutter/material.dart';

/// Presentation only: stored course ARGB values and identities never change.
class P2CourseColors {
  P2CourseColors(int? value, Brightness brightness) {
    final tint = Color(value ?? 0xFFE6F0FF);
    final hsl = HSLColor.fromColor(tint);
    final dark = brightness == Brightness.dark;
    background = dark
        ? hsl
              .withSaturation((hsl.saturation * .55).clamp(0.0, .32))
              .withLightness(.19)
              .toColor()
        : tint;
    ink = _readable(
      hsl.withSaturation(.14).withLightness(dark ? .95 : .12).toColor(),
    );
    muted = _readable(
      hsl.withSaturation(.12).withLightness(dark ? .74 : .36).toColor(),
    );
    var accentTone = dark ? .65 : .45;
    final saturation = (hsl.saturation * .65).clamp(0.0, .48);
    Color candidate() =>
        hsl.withSaturation(saturation).withLightness(accentTone).toColor();
    for (var i = 0; i < 45; i++) {
      final a = candidate().computeLuminance(),
          b = background.computeLuminance();
      if (((a > b ? a : b) + .05) / ((a > b ? b : a) + .05) >= 3) break;
      accentTone = (accentTone + (b < .2 ? .01 : -.01)).clamp(.1, .9);
    }
    accent = candidate();
  }
  late final Color background, ink, muted, accent;
  Color _readable(Color candidate) {
    final a = candidate.computeLuminance(), b = background.computeLuminance();
    final contrast = ((a > b ? a : b) + .05) / ((a > b ? b : a) + .05);
    if (contrast >= 4.5) return candidate;
    return background.computeLuminance() > .179 ? Colors.black : Colors.white;
  }
}
