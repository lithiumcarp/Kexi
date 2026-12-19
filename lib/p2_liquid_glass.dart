import 'p2_palette.dart';

import 'dart:ui' as ui;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'p2_effects.dart';
import 'p2_motion.dart';

/// A bounded live backdrop. Text and hit targets are painted above the filter.
/// Impeller can refract the background; other backends retain Gaussian glass.
class P2LiquidGlass extends StatefulWidget {
  const P2LiquidGlass({
    super.key,
    required this.child,
    this.radius = 24,
    this.sigma = 12,
    this.opaqueColor,
    this.semanticsLabel,
    this.semanticsKey,
    this.onTap,
    this.backdropProgress = 1,
    this.liquidBlurSigma,
    this.interactive = true,
    this.refractionScale = 1,
    this.constantBlurDuringReveal = false,
  });

  final Widget child;
  final double radius;
  final double sigma;
  final Color? opaqueColor;
  final String? semanticsLabel;
  final Key? semanticsKey;
  final VoidCallback? onTap;

  /// Modal surfaces can soften their backdrop in step with route arrival.
  final double backdropProgress;
  final double? liquidBlurSigma;
  final bool interactive;
  final double refractionScale;

  /// Popup chrome may reveal while the background kernel stays fixed.
  final bool constantBlurDuringReveal;

  @override
  State<P2LiquidGlass> createState() => _P2LiquidGlassState();
}

class _P2LiquidGlassState extends State<P2LiquidGlass> {
  static Future<ui.FragmentProgram>? _program;
  final Map<int, Offset> _pointers = {};
  Offset _touch = Offset.zero;
  String? _reportedMode;
  ui.FragmentShader? _shader;
  bool _loading = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!P2EffectsScope.liquidEnabledOf(context) ||
        MediaQuery.disableAnimationsOf(context)) {
      _pointers.clear();
    }
    if (P2EffectsScope.liquidEnabledOf(context) &&
        ui.ImageFilter.isShaderFilterSupported &&
        _shader == null &&
        !_loading) {
      _load();
    }
  }

  Future<void> _load() async {
    _loading = true;
    try {
      final program = await (_program ??= ui.FragmentProgram.fromAsset(
        'shaders/liquid_glass.frag',
      ));
      if (!mounted) return;
      setState(() => _shader = program.fragmentShader());
      debugPrint('LiquidGlass: Impeller refraction shader ready');
    } catch (error) {
      debugPrint('LiquidGlass: compatible Gaussian fallback ($error)');
    }
  }

  void _pointer(PointerEvent event, bool down) {
    if (!widget.interactive) return;
    final before = _pointers.isNotEmpty;
    final previousTouch = _touch;
    if (down) {
      if (!P2EffectsScope.liquidEnabledOf(context) ||
          MediaQuery.disableAnimationsOf(context)) {
        return;
      }
      _pointers[event.pointer] = event.localPosition;
      _touch = _pointers.values.first;
    } else {
      _pointers.remove(event.pointer);
      if (_pointers.isNotEmpty) _touch = _pointers.values.first;
    }
    if (before != _pointers.isNotEmpty || previousTouch != _touch) {
      setState(() {});
    }
  }

  void _move(PointerMoveEvent event) {
    if (!widget.interactive) return;
    if (!_pointers.containsKey(event.pointer)) return;
    _pointers[event.pointer] = event.localPosition;
    if (_pointers.keys.first == event.pointer) {
      setState(() => _touch = event.localPosition);
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = P2EffectsScope.enabledOf(context);
    final liquid = P2EffectsScope.liquidEnabledOf(context);
    final samplingSuspended = P2BackdropSampling.suspendedOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final backdrop = (reduced ? 1.0 : widget.backdropProgress).clamp(0.0, 1.0);
    final material = P2EffectsScope.materialOf(context);
    final optical = P2EffectsScope.liquidMaterialOf(context);
    final solid = widget.opaqueColor ?? (P2Palette.of(context).surface);
    final radius = BorderRadius.circular(widget.radius);
    final mode = !enabled
        ? 'opaque'
        : liquid && _shader != null
        ? 'liquid'
        : 'gaussian';
    if (_reportedMode != mode) {
      _reportedMode = mode;
      debugPrint('MaterialSurface: $mode (liquid=$liquid, glass=$enabled)');
    }
    var safeAncestors = true;
    context.visitAncestorElements((element) {
      final widget = element.widget;
      if ((widget is ImageFiltered && widget.enabled) ||
          widget is ColorFiltered ||
          widget is ShaderMask) {
        safeAncestors = false;
        return false;
      }
      return true;
    });
    return Semantics(
      key: widget.semanticsKey,
      label: widget.semanticsLabel,
      button: widget.onTap != null ? true : null,
      onTap: widget.onTap,
      excludeSemantics: widget.semanticsLabel != null,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) => _pointer(e, true),
        onPointerMove: _move,
        onPointerUp: (e) => _pointer(e, false),
        onPointerCancel: (e) => _pointer(e, false),
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: liquid && !reduced && _pointers.isNotEmpty ? 1 : 0),
          duration: reduced ? Duration.zero : P2Motion.settle,
          curve: P2Motion.glide,
          child: widget.child,
          builder: (context, press, child) => CustomPaint(
            // The shadow is painted only OUTSIDE the shape. A BackdropFilter
            // samples everything painted before it, including its own
            // BoxShadow; refraction then pulled that shadow into the panel
            // and drew a second, inner capsule (R11 device report).
            painter: enabled
                ? _OuterShadowPainter(
                    radius: widget.radius,
                    color: Colors.black.withValues(
                      alpha: (dark ? .22 : .08) * backdrop,
                    ),
                  )
                : null,
            child: ClipRRect(
              borderRadius: radius,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          if (!enabled) {
                            return ColoredBox(
                              color: solid.withValues(
                                alpha: solid.a * backdrop,
                              ),
                            );
                          }
                          final sigma =
                              widget.sigma *
                              material.blurScale *
                              (widget.constantBlurDuringReveal ? 1 : backdrop);
                          final liquidSigma = widget.liquidBlurSigma == null
                              ? (sigma * .72).clamp(0.0, 18.0)
                              : widget.liquidBlurSigma! *
                                    material.blurScale *
                                    (widget.constantBlurDuringReveal
                                        ? 1
                                        : backdrop);
                          final shader =
                              liquid &&
                                  !samplingSuspended &&
                                  safeAncestors &&
                                  backdrop >= .999
                              ? _shader
                              : null;
                          final frostSigma = liquid ? liquidSigma : sigma;
                          final frost = ui.ImageFilter.blur(
                            sigmaX: frostSigma,
                            sigmaY: frostSigma,
                            tileMode: TileMode.clamp,
                          );
                          final filterConfig = shader == null
                              ? null
                              : _LiquidFilterConfig(
                                  shader: shader,
                                  surface: context,
                                  viewSize: View.of(context).physicalSize,
                                  ratio: MediaQuery.devicePixelRatioOf(context),
                                  radius: widget.radius,
                                  refraction:
                                      (optical.refraction + press * .35) *
                                      widget.refractionScale.clamp(0.0, 2.0),
                                  band: P2LiquidMaterial.bandFor(
                                    constraints.biggest.shortestSide,
                                  ),
                                );
                          final liquidOpacity = dark
                              ? optical.darkOpacity
                              : optical.lightOpacity;
                          final tintOpacity = liquid
                              ? liquidOpacity +
                                    (widget.liquidBlurSigma == null ? .04 : .12)
                              : dark
                              ? material.darkOpacity
                              : material.lightOpacity;
                          final tint = DecoratedBox(
                            key: const Key('p2-liquid-body-tint'),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                stops: const [0, .32, .75, 1],
                                colors: [
                                  for (final factor in [
                                    1.04,
                                    liquid ? .78 : .9,
                                    liquid ? .78 : .9,
                                    1.0,
                                  ])
                                    solid.withValues(
                                      alpha: (tintOpacity * factor * backdrop)
                                          .clamp(0.0, 1.0),
                                    ),
                                ],
                              ),
                            ),
                          );
                          Widget buildFilter(bool scrolling) {
                            final config = scrolling ? null : filterConfig;
                            return BackdropFilter(
                              enabled:
                                  !widget.constantBlurDuringReveal ||
                                  backdrop > .001,
                              key: const Key('p2-liquid-gaussian'),
                              filter: frost,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  if (config != null)
                                    ClipPath(
                                      clipper: _LiquidRimClip(
                                        widget.radius,
                                        optical.band + 1,
                                      ),
                                      child: BackdropFilter(
                                        key: const Key('p2-liquid-refraction'),
                                        filterConfig: config,
                                        child: const SizedBox.expand(),
                                      ),
                                    ),
                                  // Tint and foreground text never enter the
                                  // filter, which samples the frosted backdrop.
                                  tint,
                                ],
                              ),
                            );
                          }

                          final scrolling = filterConfig == null
                              ? null
                              : Scrollable.maybeOf(context)
                                    ?.position
                                    .isScrollingNotifier;
                          return scrolling == null
                              ? buildFilter(false)
                              : ValueListenableBuilder<bool>(
                                  valueListenable: scrolling,
                                  builder: (context, active, child) =>
                                      buildFilter(active),
                                );
                        },
                      ),
                    ),
                  ),
                  if (liquid)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          key: const Key('p2-liquid-optical-rim'),
                          painter: _GlassRimPainter(
                            radius: widget.radius,
                            dark: dark,
                            rim: optical.rim * backdrop,
                            touch: _touch,
                            press: press,
                          ),
                        ),
                      ),
                    ),
                  if (liquid && press > .001)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          key: const Key('p2-liquid-touch-light'),
                          painter: _GlassTouchPainter(
                            radius: widget.radius,
                            touch: _touch,
                            press: press,
                            dark: dark,
                          ),
                        ),
                      ),
                    ),
                  if (enabled && !liquid)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: radius,
                            border: Border.all(
                              color: Colors.white.withValues(
                                alpha: (dark ? .10 : .22) * backdrop,
                              ),
                              width: .6,
                            ),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Colors.white.withValues(
                                  alpha:
                                      ((dark ? .025 : .065) + press * .025) *
                                      backdrop,
                                ),
                                Colors.white.withValues(alpha: 0),
                                Colors.black.withValues(
                                  alpha: (dark ? .02 : .015) * backdrop,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  // R13: keyed, so the touch light appearing on press (a
                  // conditional sibling just before it) can never shift the
                  // content into another slot and re-inflate it.
                  KeyedSubtree(
                    key: const ValueKey('p2-glass-content'),
                    child: child!,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LiquidFilterConfig implements ImageFilterConfig {
  const _LiquidFilterConfig({
    required this.shader,
    required this.surface,
    required this.viewSize,
    required this.ratio,
    required this.radius,
    required this.refraction,
    required this.band,
  });
  final ui.FragmentShader shader;
  final BuildContext surface;
  final Size viewSize;
  final double ratio, radius, refraction, band;
  static final _identity = ui.ImageFilter.blur(sigmaX: 0, sigmaY: 0);
  @override
  ui.ImageFilter? get filter => null;
  @override
  String get debugShortDescription => 'liquidGlass';
  @override
  ui.ImageFilter resolve(ImageFilterContext context) {
    final box = surface.findRenderObject();
    if (box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        !p2LiquidAllowsRefraction(box)) {
      return _identity;
    }
    final origin = box.localToGlobal(Offset.zero) * ratio;
    final size = context.bounds.size * ratio;
    if (!origin.isFinite ||
        !size.isFinite ||
        size.isEmpty ||
        viewSize.isEmpty) {
      return _identity;
    }
    // Resolve all uniforms in the backdrop's own paint pass. The shader
    // uses the texture extent to accept a viewport or surface-sized input.
    shader
      ..setFloat(2, origin.dx)
      ..setFloat(3, origin.dy)
      ..setFloat(4, size.width)
      ..setFloat(5, size.height)
      ..setFloat(6, radius * ratio)
      ..setFloat(7, refraction * ratio)
      ..setFloat(8, band * ratio)
      ..setFloat(9, viewSize.width)
      ..setFloat(10, viewSize.height);
    return ui.ImageFilter.shader(shader);
  }
}

class _LiquidRimClip extends CustomClipper<Path> {
  const _LiquidRimClip(this.radius, this.width);
  final double radius, width;

  @override
  Path getClip(Size size) {
    final outer = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(math.min(radius, size.shortestSide / 2)),
    );
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(outer);
    final rimWidth = math.min(
      width,
      P2LiquidMaterial.bandFor(size.shortestSide) + 1,
    );
    if (size.shortestSide > rimWidth * 2) {
      path.addRRect(outer.deflate(rimWidth));
    }
    return path;
  }

  @override
  bool shouldReclip(_LiquidRimClip old) =>
      old.radius != radius || old.width != width;
}

class _OuterShadowPainter extends CustomPainter {
  const _OuterShadowPainter({required this.radius, required this.color});
  final double radius;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    if (color.a <= 0) return;
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(math.min(radius, size.shortestSide / 2)),
    );
    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect((Offset.zero & size).inflate(40))
        ..addRRect(shape),
    );
    canvas.drawRRect(
      shape.shift(const Offset(0, 4)),
      Paint()
        ..color = color
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OuterShadowPainter old) =>
      old.radius != radius || old.color != color;
}

/// Offscreen passes change the shader's backdrop origin during transitions.
bool p2LiquidAllowsRefraction(RenderObject surface) {
  RenderObject? ancestor = surface.parent;
  while (ancestor != null) {
    if ((ancestor is RenderOpacity && ancestor.opacity < .999) ||
        (ancestor is RenderAnimatedOpacity && ancestor.opacity.value < .999) ||
        ancestor is RenderShaderMask) {
      return false;
    }
    if (ancestor is RenderTransform &&
        ancestor.child != null &&
        !ancestor.child!.getTransformTo(ancestor).isIdentity()) {
      return false;
    }
    ancestor = ancestor.parent;
  }
  return true;
}

class P2GlassIconButton extends StatelessWidget {
  const P2GlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => P2LiquidGlass(
    radius: 24,
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        maximumSize: const Size(48, 48),
        padding: const EdgeInsets.all(12),
        foregroundColor: Theme.of(context).colorScheme.primary,
      ),
      icon: Icon(icon, size: 22),
    ),
  );
}

class _GlassRimPainter extends CustomPainter {
  const _GlassRimPainter({
    required this.radius,
    required this.dark,
    required this.rim,
    required this.touch,
    required this.press,
  });
  final double radius, rim, press;
  final bool dark;
  final Offset touch;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      rect.deflate(.5),
      Radius.circular(radius),
    );
    final strength = dark ? rim * .82 : rim;
    final light = ui.Gradient.linear(
      rect.topLeft,
      rect.bottomRight,
      [
        Colors.white.withValues(alpha: strength * .45),
        Colors.white.withValues(alpha: strength * 1.05),
        Colors.white.withValues(alpha: strength * .12),
        Colors.black.withValues(alpha: dark ? .18 : .09),
        Colors.white.withValues(alpha: strength * .35),
      ],
      [0, .18, .48, .78, 1],
    );
    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .9
        ..shader = light,
    );
    canvas.drawRRect(
      shape.deflate(.55),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .35
        ..color = (dark ? Colors.white : Colors.black).withValues(
          alpha: dark ? .035 : .018,
        ),
    );
  }

  @override
  bool shouldRepaint(_GlassRimPainter old) =>
      radius != old.radius || dark != old.dark || rim != old.rim;
}

class _GlassTouchPainter extends CustomPainter {
  const _GlassTouchPainter({
    required this.radius,
    required this.touch,
    required this.press,
    required this.dark,
  });
  final double radius, press;
  final Offset touch;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
    );
    final spread = size.shortestSide * 1.15;
    canvas.drawCircle(
      touch,
      spread,
      Paint()
        ..shader = ui.Gradient.radial(touch, spread, [
          Colors.white.withValues(alpha: press * (dark ? .07 : .095)),
          Colors.white.withValues(alpha: 0),
        ]),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlassTouchPainter old) =>
      radius != old.radius ||
      touch != old.touch ||
      press != old.press ||
      dark != old.dark;
}

/// A thin selection layer in the same glass, with no nested backdrop filter.
class P2GlassNavIndicator extends StatefulWidget {
  const P2GlassNavIndicator({super.key, required this.selected});
  final int selected;
  @override
  State<P2GlassNavIndicator> createState() => _P2GlassNavIndicatorState();
}

class _P2GlassNavIndicatorState extends State<P2GlassNavIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: P2Motion.settle,
    value: 1,
  );
  late double _from = widget.selected.toDouble(),
      _to = widget.selected.toDouble();
  double _stretchFrom = 0;
  double get _eased => P2Motion.glide.transform(_motion.value);
  double get _position => ui.lerpDouble(_from, _to, _eased)!;
  double get _stretch =>
      (ui.lerpDouble(_stretchFrom, 0, _eased)! +
              math.sin(math.pi * _motion.value) *
                  .065 *
                  (_to - _from).abs().clamp(0, 1))
          .clamp(0, .1);
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.stop();
      _from = _to = widget.selected.toDouble();
      _stretchFrom = 0;
      _motion.value = 1;
    }
  }

  @override
  void didUpdateWidget(P2GlassNavIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected == widget.selected) return;
    final position = _position, stretch = _stretch;
    _motion.stop();
    _from = position;
    _to = widget.selected.toDouble();
    _stretchFrom = stretch;
    if (MediaQuery.disableAnimationsOf(context)) {
      _from = _to;
      _stretchFrom = 0;
      _motion.value = 1;
    } else {
      _motion.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final liquid = P2EffectsScope.liquidEnabledOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _motion,
        builder: (context, _) => LayoutBuilder(
          builder: (context, constraints) {
            final stretch = liquid && !MediaQuery.disableAnimationsOf(context)
                ? _stretch
                : 0.0;
            final baseWidth = constraints.maxWidth / 3;
            final width = baseWidth * (1 + stretch),
                height = constraints.maxHeight / (1 + stretch * .35);
            final centre = (baseWidth * .5 + _position * baseWidth).clamp(
              width / 2,
              constraints.maxWidth - width / 2,
            );
            final tint = liquid
                ? Theme.of(context).colorScheme.primary
                      .withValues(alpha: dark ? .16 : .12)
                : P2Palette.of(context).selected;
            return Stack(
              children: [
                Positioned(
                  left: centre - width / 2,
                  top: (constraints.maxHeight - height) / 2,
                  width: width,
                  height: height,
                  child: DecoratedBox(
                    key: const Key('p2-nav-indicator'),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(30),
                      gradient: liquid
                          ? LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                tint,
                                tint.withValues(alpha: tint.a * .7),
                                tint,
                              ],
                            )
                          : null,
                      color: liquid ? null : tint,
                      border: Border.all(
                        color: Colors.white.withValues(
                          alpha: liquid
                              ? (dark ? .16 : .45)
                              : dark
                              ? .12
                              : .6,
                        ),
                        width: .7,
                      ),
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
