import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Unclipped text/number crossfade for small labels that change in place.
///
/// [AnimatedSwitcher]'s default layout is a [Stack] (hard-edge clip on
/// overflow); combined with a slide this reads as text cut by an invisible
/// box. Here children overlap in a `Clip.none` stack and leave through
/// opacity, a short drift and a Gaussian blur, so nothing is sliced.
class AiSoftSwitcher extends StatelessWidget {
  const AiSoftSwitcher({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 240),
    this.drift = 4,
    this.blur = 4,
    this.alignment = Alignment.centerLeft,
  });
  final Widget child;
  final Duration duration;

  /// Vertical travel in logical pixels (kept well under one line).
  final double drift, blur;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: reduced ? Duration.zero : duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(
        clipBehavior: Clip.none,
        alignment: alignment,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) => AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) {
          final v = animation.value;
          final incoming = animation.status != AnimationStatus.reverse;
          final sigma = blur * (1 - v);
          Widget out = Transform.translate(
            offset: Offset(0, (incoming ? 1 : -1) * drift * (1 - v)),
            child: child,
          );
          if (sigma > .05) {
            out = ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: sigma,
                sigmaY: sigma,
                tileMode: TileMode.decal,
              ),
              child: out,
            );
          }
          return Opacity(opacity: v.clamp(0.0, 1.0), child: out);
        },
      ),
      child: child,
    );
  }
}
