import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Dims the area outside a popup after its live backdrop has been painted.
///
/// The route must use a transparent barrier. [builder] should return its full
/// viewport layout and put `panelKey` on the actual constrained panel box.
/// Its rounded outline is measured during every paint, including the first one.
class P2PopupScrim extends StatefulWidget {
  const P2PopupScrim({
    super.key,
    this.color = const Color(0x73000000),
    this.radius = 26,
    this.animation,
    required this.builder,
  }) : assert(radius >= 0);

  final Color color;
  final double radius;
  final Animation<double>? animation;

  /// Builds the popup layout with the stable key used to locate its panel.
  final Widget Function(BuildContext context, GlobalKey panelKey) builder;

  @override
  State<P2PopupScrim> createState() => _P2PopupScrimState();
}

class _P2PopupScrimState extends State<P2PopupScrim> {
  final GlobalKey _panelKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    return _PopupScrimPaint(
      panelKey: _panelKey,
      color: widget.color,
      animation: widget.animation,
      radius: widget.radius,
      child: widget.builder(context, _panelKey),
    );
  }
}

class _PopupScrimPaint extends SingleChildRenderObjectWidget {
  const _PopupScrimPaint({
    required this.panelKey,
    required this.color,
    required this.radius,
    required this.animation,
    required super.child,
  });

  final GlobalKey panelKey;
  final Color color;
  final double radius;
  final Animation<double>? animation;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPopupScrim(
    panelKey: panelKey,
    color: color,
    radius: radius,
    animation: animation,
  );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPopupScrim renderObject,
  ) {
    renderObject
      ..color = color
      ..animation = animation
      ..radius = radius;
  }
}

class _RenderPopupScrim extends RenderProxyBox {
  _RenderPopupScrim({
    required this.panelKey,
    required this._color,
    required this._radius,
    required this._animation,
  });

  final GlobalKey panelKey;
  Color _color;
  double _radius;
  Animation<double>? _animation;
  set animation(Animation<double>? value) {
    if (value == _animation) return;
    if (attached) _animation?.removeListener(markNeedsPaint);
    _animation = value;
    if (attached) _animation?.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _animation?.removeListener(markNeedsPaint);
    super.detach();
  }

  set color(Color value) {
    if (value == _color) return;
    _color = value;
    markNeedsPaint();
  }

  set radius(double value) {
    if (value == _radius) return;
    _radius = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    // A BackdropFilter below this render object must sample the unshaded scene.
    super.paint(context, offset);
    final color = _color.withValues(
      alpha: _color.a * (_animation?.value ?? 1).clamp(0.0, 1.0),
    );
    if (color.a == 0) return;

    final viewport = offset & size;
    final scrim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(viewport);
    final panel = panelKey.currentContext?.findRenderObject();
    if (panel is RenderBox && panel.attached && panel.hasSize) {
      final rect = MatrixUtils.transformRect(
        panel.getTransformTo(this),
        Offset.zero & panel.size,
      ).shift(offset);
      scrim.addRRect(
        RRect.fromRectAndRadius(
          rect,
          panel.size.isEmpty
              ? Radius.circular(_radius)
              : Radius.elliptical(
                  _radius * rect.width / panel.size.width,
                  _radius * rect.height / panel.size.height,
                ),
        ),
      );
    }

    // Clipping also contains a panel whose bounds extend outside the viewport.
    context.canvas
      ..save()
      ..clipRect(viewport)
      ..drawPath(scrim, Paint()..color = color)
      ..restore();
  }
}
