import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'p2_palette.dart';
import 'p2_motion.dart';

/// Remains behind the Navigator while both route surfaces are scaled inward.
class P2RouteCanvas extends StatelessWidget {
  const P2RouteCanvas({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: child,
  );
}

/// Keep OS icons legible when a local onboarding preview overrides app theme.
class P2SystemAppearance extends StatelessWidget {
  const P2SystemAppearance({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: Theme.of(context).scaffoldBackgroundColor,
            systemNavigationBarIconBrightness: dark
                ? Brightness.light
                : Brightness.dark,
            systemNavigationBarContrastEnforced: false,
          ),
      child: child,
    );
  }
}

// Bound custom-color history while retaining the common light/dark pairs.
final _themes = <(Brightness, int, bool), ThemeData>{};
ThemeData p2AppTheme(
  Brightness brightness,
  int backgroundSeed, {
  bool predictiveBack = false,
}) {
  final key = (brightness, backgroundSeed, predictiveBack);
  final cached = _themes[key];
  if (cached != null) return cached;
  if (_themes.length >= 24) _themes.remove(_themes.keys.first);
  return _themes[key] = _buildAppTheme(
    brightness,
    backgroundSeed,
    predictiveBack,
  );
}

ThemeData _buildAppTheme(
  Brightness brightness,
  int backgroundSeed,
  bool predictiveBack,
) {
  final palette = P2Palette(
    seed: Color(backgroundSeed),
    brightness: brightness,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    extensions: [palette],
    colorScheme: palette.scheme,
    scaffoldBackgroundColor: palette.background,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        TargetPlatform.android: predictiveBack
            ? const P2PageTransitions(predictiveBack: true)
            : const P2PageTransitions(),
      },
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: palette.inset,
      centerTitle: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: palette.primary,
        foregroundColor: palette.dark ? palette.background : Colors.white,
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: BorderSide(color: palette.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: BorderSide(color: palette.primary),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
  );
}
