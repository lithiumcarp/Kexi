import 'dart:ui';

/// Source-pixel geometry shared by preview and the native JPEG crop.
class AvatarCropState {
  AvatarCropState(this.size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.shortestSide <= 0) {
      throw ArgumentError('图片尺寸无效');
    }
    reset();
  }
  final Size size;
  double zoom = 1;
  late Offset center;
  double get side => size.shortestSide / zoom;
  Rect get rect => Rect.fromCenter(center: center, width: side, height: side);
  double scale(double viewport) => viewport / side;
  void reset() {
    zoom = 1;
    center = Offset(size.width / 2, size.height / 2);
  }

  void _clamp() => center = Offset(
    center.dx.clamp(side / 2, size.width - side / 2),
    center.dy.clamp(side / 2, size.height - side / 2),
  );
  void setZoom(double value) {
    zoom = value.clamp(1.0, 4.0);
    _clamp();
  }

  void move(Offset delta) {
    center += delta;
    _clamp();
  }

  Offset anchor(Offset focalFromCenter, double viewport) =>
      center + focalFromCenter / scale(viewport);
  void transform(
    Offset anchor,
    Offset focalFromCenter,
    double viewport,
    double value,
  ) {
    zoom = value.clamp(1.0, 4.0);
    center = anchor - focalFromCenter / scale(viewport);
    _clamp();
  }
}
