import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// The actual orb and the settings simulation use identical logical bounds.
class AiOrbLayout {
  AiOrbLayout(this.size, this.safe) {
    top = math.min(safe.top + 90, math.max(0, size.height - extent));
    bottom = (size.height - safe.bottom - 146).clamp(
      top,
      math.max(top, size.height - extent),
    );
  }
  static const extent = 56.0;
  final Size size;
  final EdgeInsets safe;
  late final double top, bottom;
  Offset position(bool right, double fraction) => Offset(
    (right ? size.width - 70 : 14.0).clamp(
      0.0,
      math.max(0.0, size.width - extent),
    ),
    top + (bottom - top) * fraction.clamp(0, 1),
  );
  Offset clamp(Offset position) => Offset(
    position.dx.clamp(
      math.min(4, math.max(0, size.width - extent)),
      math.max(0, size.width - 60),
    ),
    position.dy.clamp(top, bottom),
  );
  bool rightOf(Offset position) => position.dx + extent / 2 > size.width / 2;
  double fractionOf(Offset position) =>
      bottom == top ? .5 : ((position.dy - top) / (bottom - top)).clamp(0, 1);
}
