import 'package:flutter/material.dart';

/// R12d: a course colour as a FOREGROUND (icon, glyph, accent text).
///
/// Imported timetables often carry pastel tile colours (e.g. #E6F0FF). Used
/// directly for an icon on a light card they are nearly invisible (device
/// report "图标颜色奇浅无比"). This keeps the hue, lifts saturation a little
/// and moves lightness until the colour reaches [minContrast] against
/// [background] (WCAG: 4.5 text, 3.0 graphics; we use 4.5 for small icons).
Color r12Ink(Color color, Color background, {double minContrast = 4.5}) {
  if (_contrast(color, background) >= minContrast) return color;
  final hsl = HSLColor.fromColor(color.withValues(alpha: 1));
  final darkBg = background.computeLuminance() < .4;
  final sat = hsl.saturation < .08 ? hsl.saturation : (hsl.saturation * 1.15).clamp(.35, .85);
  var best = color;
  for (var i = 1; i <= 40; i++) {
    final l = darkBg
        ? (hsl.lightness + i * .02).clamp(0.0, .95)
        : (hsl.lightness - i * .02).clamp(.08, 1.0);
    best = hsl.withSaturation(sat.toDouble()).withLightness(l.toDouble()).toColor();
    if (_contrast(best, background) >= minContrast) return best;
  }
  return best;
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + .05) / (lo + .05);
}
