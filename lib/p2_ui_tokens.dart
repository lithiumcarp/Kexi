import 'package:flutter/widgets.dart';

abstract final class P2Layout {
  static const gutter = 16.0;
  static const cardPadding = 16.0;
  static const fieldGap = 12.0;
  static const sectionGap = 24.0;
  static const contentWidth = 720.0;
  static const cardRadius = 20.0;
  static EdgeInsets pagePadding(double width, EdgeInsets current) {
    final outer = width >= 600 ? 24.0 : gutter;
    final extra = ((width - contentWidth) / 2 - outer).clamp(
      0.0,
      double.infinity,
    );
    return current.copyWith(left: outer + extra, right: outer + extra);
  }
}
