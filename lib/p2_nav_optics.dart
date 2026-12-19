import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'p2_effects.dart';
import 'p2_liquid_glass.dart';
import 'p2_palette.dart';

class P2NavLensGuard {
  bool safe = true;
}

/// Plate, background lens, and glyph input are siblings: no recursive sampling.
class P2NavOpticalLayers extends StatelessWidget {
  const P2NavOpticalLayers({
    super.key,
    required this.lens,
    required this.plate,
    required this.pressure,
    required this.level,
    required this.liquid,
    required this.reduced,
    required this.guard,
    required this.backgroundShader,
    required this.tabsShader,
    required this.tabs,
    required this.glyphs,
    required this.selected,
  });
  final Rect lens;
  final Size plate;
  final double pressure, level;
  final bool liquid, reduced;
  final P2NavLensGuard guard;
  final ui.FragmentShader? backgroundShader, tabsShader;
  final Widget tabs;
  final P2NavGlyphCache glyphs;
  final int selected;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = P2Palette.of(context).primary;
    final opticallyActive =
        liquid &&
        !reduced &&
        !P2BackdropSampling.suspendedOf(context) &&
        backgroundShader != null &&
        tabsShader != null;
    final warpTabs = opticallyActive && pressure > .002;
    if (warpTabs) glyphs.update(context, plate, selected);
    final tint = liquid
        ? primary.withValues(alpha: dark ? .095 : .065)
        : P2Palette.of(context).selected;
    Widget surface = DecoratedBox(
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(lens.height / 2),
        border: Border.all(
          color: Colors.white.withValues(
            alpha: liquid ? (dark ? .26 : .66) : .3,
          ),
          width: .7,
        ),
      ),
      child: const SizedBox.expand(),
    );
    if (opticallyActive) {
      surface = BackdropFilter(
        key: const Key('p2-nav-lens-filter'),
        filterConfig: _LensFilter(
          backgroundShader!,
          MediaQuery.devicePixelRatioOf(context),
          Rect.fromLTWH(0, 0, lens.width, lens.height),
          pressure,
          level,
          false,
          guard,
        ),
        child: surface,
      );
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: P2LiquidGlass(
            key: const Key('p2-liquid-nav'),
            radius: 36,
            interactive: false,
            child: const SizedBox.expand(),
          ),
        ),
        Positioned.fromRect(
          rect: lens,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: DecoratedBox(
                key: const Key('p2-nav-indicator'),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(lens.height / 2),
                  boxShadow: liquid
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: pressure * (dark ? .20 : .10),
                            ),
                            blurRadius: 9,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : null,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(lens.height / 2),
                  child: surface,
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: _RowOcclusion(
            hole: warpTabs ? lens : null,
            child: Padding(padding: const EdgeInsets.all(5), child: tabs),
          ),
        ),
        if (warpTabs && glyphs.image != null)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: CustomPaint(
                  painter: _GlyphLensPainter(
                    tabsShader!,
                    glyphs.image!,
                    glyphs.extent,
                    lens,
                    pressure,
                    level,
                  ),
                ),
              ),
            ),
          ),
        if (liquid)
          Positioned.fromRect(
            rect: lens,
            child: IgnorePointer(
              child: CustomPaint(
                painter: _LensLight(pressure, dark),
                child: const SizedBox.expand(),
              ),
            ),
          ),
      ],
    );
  }
}

/// Refraction equation adapted from Quota Glass / Kyant Backdrop; see NOTICE.
class _LensFilter implements ImageFilterConfig {
  const _LensFilter(
    this.shader,
    this.ratio,
    this.lens,
    this.pressure,
    this.level,
    this.foreground,
    this.guard,
  );
  final ui.FragmentShader shader;
  final double ratio, pressure, level;
  final Rect lens;
  final bool foreground;
  final P2NavLensGuard guard;
  @override
  ui.ImageFilter? get filter => null;
  @override
  String get debugShortDescription => 'navCircularLens';
  @override
  ui.ImageFilter resolve(ImageFilterContext context) {
    final strength = foreground
        ? pressure * pressure * (3 - 2 * pressure)
        : 1.0;
    final radius = lens.height / 2;
    shader
      ..setFloat(
        2,
        ((foreground ? 0 : context.bounds.left) + lens.left) * ratio,
      )
      ..setFloat(3, ((foreground ? 0 : context.bounds.top) + lens.top) * ratio)
      ..setFloat(4, lens.width * ratio)
      ..setFloat(5, lens.height * ratio)
      ..setFloat(6, radius * ratio)
      ..setFloat(7, P2LiquidMaterial.bandFor(lens.shortestSide) * ratio)
      ..setFloat(
        8,
        guard.safe
            ? ((2.75 + .55 * pressure) * (.80 + .32 * level)).clamp(
                    0.0,
                    lens.height * .095,
                  ) *
                  strength *
                  ratio
            : 0,
      )
      ..setFloat(9, (.045 + .04 * pressure) * (.8 + .4 * level))
      ..setFloat(10, .03);
    return ui.ImageFilter.shader(shader);
  }
}

/// Paint clipping only. The original row still owns its full hit/semantics area.
class _RowOcclusion extends SingleChildRenderObjectWidget {
  const _RowOcclusion({required this.hole, required super.child});
  final Rect? hole;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderRowOcclusion(hole);
  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderRowOcclusion renderObject,
  ) {
    renderObject.hole = hole;
    renderObject.markNeedsPaint();
  }
}

class _RenderRowOcclusion extends RenderProxyBox {
  _RenderRowOcclusion(this.hole);
  Rect? hole;
  @override
  void paint(PaintingContext context, Offset offset) {
    final cutout = hole;
    if (cutout == null) {
      super.paint(context, offset);
      return;
    }
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(
        RRect.fromRectAndRadius(cutout, Radius.circular(cutout.height / 2)),
      );
    layer = context.pushClipPath(
      needsCompositing,
      offset,
      Offset.zero & size,
      path,
      super.paint,
      oldLayer: layer is ClipPathLayer ? layer as ClipPathLayer : null,
    );
  }
}

class P2NavPaintGuard extends SingleChildRenderObjectWidget {
  const P2NavPaintGuard({super.key, required this.guard, required super.child});
  final P2NavLensGuard guard;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderNavGuard(guard);
  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderProxyBox renderObject,
  ) {
    (renderObject as _RenderNavGuard).guard = guard;
    renderObject.markNeedsPaint();
  }
}

class _RenderNavGuard extends RenderProxyBox {
  _RenderNavGuard(this.guard);
  P2NavLensGuard guard;
  @override
  void paint(PaintingContext context, Offset offset) {
    guard.safe = p2LiquidAllowsRefraction(this);
    super.paint(context, offset);
  }
}

class _LensLight extends CustomPainter {
  const _LensLight(this.pressure, this.dark);
  final double pressure;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(.6);
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.height / 2),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .9
      ..shader = ui.Gradient.linear(
        rect.topLeft,
        rect.bottomRight,
        [
          Colors.white.withValues(alpha: (dark ? .28 : .50) + .18 * pressure),
          Colors.white.withValues(alpha: .035),
          Colors.white.withValues(alpha: .30 + .12 * pressure),
        ],
        [.0, .52, 1.0],
      );
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_LensLight old) =>
      old.pressure != pressure || old.dark != dark;
}

/// A fixed-size GPU texture of static navigation glyphs. Rebuilt only for
/// selection/theme/metrics changes; no screen capture or CPU pixel readback.
class P2NavGlyphCache {
  ui.Image? image;
  Size extent = Size.zero;
  Object? _signature;
  static const margin = 22.0;
  void update(BuildContext context, Size plate, int selected) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final scaler = MediaQuery.textScalerOf(context);
    final base = DefaultTextStyle.of(context).style;
    final primary = P2Palette.of(context).primary;
    final ink = Theme.of(context).colorScheme.onSurfaceVariant;
    final locale = Localizations.maybeLocaleOf(context);
    final signature = (
      plate,
      ratio,
      scaler.scale(11),
      base,
      primary,
      ink,
      selected,
      locale,
    );
    if (signature == _signature && image != null) return;
    _signature = signature;
    extent = Size(plate.width + margin * 2, plate.height + margin * 2);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(ratio);
    final cell = (plate.width - 10) / 3;
    final icons = [
      Icons.home_outlined,
      Icons.calendar_month_outlined,
      Icons.person_outline_rounded,
    ];
    final labels = ['首页', '课表', '我的'];
    for (var i = 0; i < 3; i++) {
      final color = i == selected ? primary : ink;
      final caption = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: base.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
        textScaler: scaler,
        locale: locale,
        textDirection: Directionality.of(context),
      )..layout();
      final icon = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icons[i].codePoint),
          style: TextStyle(
            fontFamily: icons[i].fontFamily,
            fontSize: 21,
            height: 1,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = margin + 5 + (i + .5) * cell;
      final y = margin + 5 + (54 - 21 - caption.height) / 2;
      icon.paint(
        canvas,
        Offset(x - icon.width / 2, y + (21 - icon.height) / 2),
      );
      caption.paint(canvas, Offset(x - caption.width / 2, y + 21));
      icon.dispose();
      caption.dispose();
    }
    final picture = recorder.endRecording();
    final next = picture.toImageSync(
      (extent.width * ratio).ceil(),
      (extent.height * ratio).ceil(),
    );
    picture.dispose();
    image?.dispose();
    image = next;
  }

  void dispose() {
    image?.dispose();
    image = null;
  }
}

class _GlyphLensPainter extends CustomPainter {
  const _GlyphLensPainter(
    this.shader,
    this.image,
    this.extent,
    this.lens,
    this.pressure,
    this.level,
  );
  final ui.FragmentShader shader;
  final ui.Image image;
  final Size extent;
  final Rect lens;
  final double pressure, level;
  @override
  void paint(Canvas canvas, Size size) {
    const margin = P2NavGlyphCache.margin;
    final localLens = lens.shift(const Offset(margin, margin));
    shader
      ..setFloat(0, extent.width)
      ..setFloat(1, extent.height)
      ..setFloat(2, localLens.left)
      ..setFloat(3, localLens.top)
      ..setFloat(4, localLens.width)
      ..setFloat(5, localLens.height)
      ..setFloat(6, localLens.height / 2)
      ..setFloat(7, P2LiquidMaterial.bandFor(localLens.shortestSide))
      ..setFloat(
        8,
        ((2.75 + .55 * pressure) * (.80 + .32 * level)).clamp(
              0.0,
              localLens.height * .095,
            ) *
            pressure *
            pressure *
            (3 - 2 * pressure),
      )
      ..setFloat(9, (.045 + .04 * pressure) * (.8 + .4 * level))
      ..setFloat(10, .03)
      ..setImageSampler(0, image);
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(lens, Radius.circular(lens.height / 2)),
    );
    canvas.translate(-margin, -margin);
    canvas.drawRect(Offset.zero & extent, Paint()..shader = shader);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlyphLensPainter old) =>
      old.image != image ||
      old.lens != lens ||
      old.pressure != pressure ||
      old.level != level;
}
