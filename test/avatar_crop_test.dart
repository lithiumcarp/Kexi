import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/avatar_crop.dart';

void main() {
  test('portrait/landscape zoom and edge pan always cover the crop square', () {
    for (final size in [const Size(1000, 400), const Size(400, 1000)]) {
      final state = AvatarCropState(size);
      expect(state.rect.width, 400);
      expect(state.rect.height, 400);
      state.setZoom(2);
      expect(state.rect.width, 200);
      state.move(const Offset(5000, -5000));
      expect(state.rect.right, lessThanOrEqualTo(size.width));
      expect(state.rect.top, 0);
      state.setZoom(1);
      expect(state.rect.left, greaterThanOrEqualTo(0));
      expect(state.rect.bottom, lessThanOrEqualTo(size.height));
      state.reset();
      expect(state.rect.center, Offset(size.width / 2, size.height / 2));
    }
  });
  test('pinch keeps source focal point stationary until the image edge', () {
    final state = AvatarCropState(const Size(1200, 800));
    const focal = Offset(25, -20);
    final anchor = state.anchor(focal, 300);
    state.transform(anchor, focal, 300, 2);
    expect(state.anchor(focal, 300).dx, closeTo(anchor.dx, .00001));
    expect(state.anchor(focal, 300).dy, closeTo(anchor.dy, .00001));
    state.transform(anchor, const Offset(-9000, 9000), 300, 100);
    expect(state.zoom, 4);
    expect(state.rect.left, greaterThanOrEqualTo(0));
    expect(state.rect.bottom, lessThanOrEqualTo(800));
  });
}
