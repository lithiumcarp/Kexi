import 'package:flutter/material.dart';

import 'local_preferences.dart' show p2A2StoneSeed, p2LegacyDefaultSeed;

/// R11: A2.5 warm stone is the default baseline; the old mist blue remains.
const p2DefaultSeed = p2A2StoneSeed;
const p2CoolStoneSeed = 0xFF7D8791;
const p2PalettePresets = <String, Color>{
  '暖石': Color(p2A2StoneSeed),
  '冷石': Color(p2CoolStoneSeed),
  '雾蓝': Color(p2LegacyDefaultSeed),
  '雾绿': Color(0xFF789D8B),
  '浅紫': Color(0xFF9484B2),
  '暖杏': Color(0xFFB89474),
  '雾玫瑰': Color(0xFFB692A9),
  '暖灰': Color(0xFF9F9688),
};

@immutable
class P2Palette extends ThemeExtension<P2Palette> {
  const P2Palette({required this.seed, required this.brightness});
  final Color seed;
  final Brightness brightness;
  bool get dark => brightness == Brightness.dark;

  /// Exact R10 design-token values for the warm-stone baseline.
  bool get _a2 => seed.toARGB32() == p2A2StoneSeed;

  /// Navigation-selection blue: only for nav state / explicit focus.
  Color get navSelected =>
      dark ? const Color(0xFF60ACFF) : const Color(0xFF1677D2);

  /// Low-saturation warm terracotta for "starting soon".
  Color get timeUrgency =>
      dark ? const Color(0xFFD8A784) : const Color(0xFFA17452);
  Color get danger => dark ? const Color(0xFFE58E8E) : const Color(0xFFB55150);
  Color get orbSurface =>
      dark ? const Color(0xFF2B2F33) : const Color(0xFFF5F6F8);
  Color get orbInk => dark ? const Color(0xFFDDE3EC) : const Color(0xFF414D62);
  HSLColor get _seed => HSLColor.fromColor(seed);
  Color _tone(double lightness, double saturation) => HSLColor.fromAHSL(
    1,
    _seed.hue,
    (saturation * (_seed.saturation / .36).clamp(0.0, 1.35)).clamp(0.0, .65),
    lightness,
  ).toColor();
  Color get background => _a2
      ? (dark ? const Color(0xFF17191B) : const Color(0xFFFAF9F7))
      : !dark && seed.toARGB32() == p2LegacyDefaultSeed
      ? const Color(0xFFF6F8FB)
      : _tone(dark ? .115 : .972, dark ? .17 : .30);
  Color get backgroundEnd =>
      _a2 ? background : (dark ? _tone(.09, .17) : background);
  Color get surface => _a2
      ? (dark ? const Color(0xFF24272A) : Colors.white)
      : (dark ? _tone(.165, .13) : Colors.white);
  Color get inset => _a2
      ? (dark ? const Color(0xFF303438) : const Color(0xFFF2F2F0))
      : _tone(dark ? .145 : .965, dark ? .14 : .20);
  Color get ink => _a2
      ? (dark ? const Color(0xFFF4F5F3) : const Color(0xFF1E2429))
      : _tone(dark ? .945 : .12, .12);
  Color get muted => _a2
      ? (dark ? const Color(0xFFB5BABE) : const Color(0xFF606971))
      : _tone(dark ? .73 : .36, .13);
  Color get outline => _tone(dark ? .45 : .60, .14);
  Color get line => _a2
      ? (dark ? const Color(0xFF3A3F44) : const Color(0xFFE7E9E8))
      : _tone(dark ? .255 : .87, .18);
  Color get selected => _a2
      ? (dark ? const Color(0xFF34393E) : const Color(0xFFEDEBE7))
      : _tone(dark ? .235 : .91, .32);
  Color get primary {
    if (_a2) return dark ? const Color(0xFFE9ECEE) : const Color(0xFF303842);
    var color = _tone(dark ? .76 : .40, .43);
    if (!dark) {
      var lightness = .40;
      while ((1.05 / (color.computeLuminance() + .05)) < 4.5 &&
          lightness > .15) {
        lightness -= .01;
        color = _tone(lightness, .43);
      }
    }
    return color;
  }

  ColorScheme get scheme =>
      ColorScheme.fromSeed(seedColor: seed, brightness: brightness).copyWith(
        primary: primary,
        onPrimary: dark ? background : Colors.white,
        primaryContainer: selected,
        onPrimaryContainer: ink,
        surface: surface,
        onSurface: ink,
        onSurfaceVariant: muted,
        surfaceContainerLowest: backgroundEnd,
        surfaceContainerLow: inset,
        surfaceContainer: surface,
        surfaceContainerHigh: _tone(dark ? .19 : .95, .13),
        surfaceContainerHighest: _tone(dark ? .215 : .935, .13),
        outline: outline,
        outlineVariant: line,
      );
  static P2Palette of(BuildContext context) =>
      Theme.of(context).extension<P2Palette>() ??
      P2Palette(
        seed: const Color(p2DefaultSeed),
        brightness: Theme.of(context).brightness,
      );
  @override
  P2Palette copyWith({Color? seed, Brightness? brightness}) => P2Palette(
    seed: seed ?? this.seed,
    brightness: brightness ?? this.brightness,
  );
  @override
  P2Palette lerp(covariant P2Palette? other, double t) => other == null
      ? this
      : P2Palette(
          seed: Color.lerp(seed, other.seed, t)!,
          brightness: t < .5 ? brightness : other.brightness,
        );
}
