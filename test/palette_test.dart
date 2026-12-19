import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_palette.dart';
import 'package:ruqiclass_p0/local_preferences.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
}

void main() {
  test('old preferences default to the existing light palette and independent seed persists', () {
    final data = const LocalPreferences().toJson();
    data.remove('backgroundSeed');
    expect(LocalPreferences.fromJson(data).backgroundSeed, 0xFF527FAE);
    final changed = LocalPreferences.fromJson(data)
        .copyWith(backgroundSeed: 0xFFB692A9);
    expect(
      LocalPreferences.fromJson(changed.toJson()).backgroundSeed,
      0xFFB692A9,
    );
    expect(changed.liquidLevel, FrostedGlassLevel.medium);
    expect(
      P2Palette(
        seed: const Color(0xFF527FAE),
        brightness: Brightness.light,
      ).background,
      const Color(0xFFF6F8FB),
    );
  });
  test('presets and hue extremes keep paired hue and readable text in light and dark', () {
    for (final seed in [
      ...p2PalettePresets.values,
      for (var hue = 0; hue < 360; hue += 30)
        HSLColor.fromAHSL(1, hue.toDouble(), .6, .55).toColor(),
      Colors.black,
      Colors.white,
    ]) {
      final a = P2Palette(seed: seed, brightness: Brightness.light),
          b = P2Palette(seed: seed, brightness: Brightness.dark);
      expect(contrast(a.ink, a.background), greaterThanOrEqualTo(4.5));
      expect(contrast(a.muted, a.surface), greaterThanOrEqualTo(4.5));
      expect(contrast(b.ink, b.background), greaterThanOrEqualTo(4.5));
      expect(contrast(b.muted, b.surface), greaterThanOrEqualTo(4.5));
      expect(contrast(a.primary, Colors.white), greaterThanOrEqualTo(4.5));
      expect(contrast(b.primary, b.background), greaterThanOrEqualTo(4.5));
      if (HSLColor.fromColor(seed).saturation > .05) {
        final ha = HSLColor.fromColor(a.background).hue,
            hb = HSLColor.fromColor(b.background).hue;
        final d = (ha - hb).abs();
        // Near-white 8-bit RGB backgrounds quantize hue; test the accent
        // as the stronger signal and allow one RGB step in the background.
        expect(d > 180 ? 360 - d : d, lessThanOrEqualTo(30));
        final accent =
            (HSLColor.fromColor(a.primary).hue -
                    HSLColor.fromColor(b.primary).hue)
                .abs();
        expect(accent > 180 ? 360 - accent : accent, lessThan(3));
      }
    }
  });
}
