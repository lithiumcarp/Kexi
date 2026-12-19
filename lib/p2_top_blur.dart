import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'p2_effects.dart';
import 'local_preferences.dart';
import 'p2_palette.dart';
import 'p2_top_kernel.dart';

const double p2ToolbarExtent = 16;
const double p2PrimaryFadeExtent = 92;
const double p2BackToolbarExtent = 64;

/// One live backdrop: one prefilter, two Gaussian passes, one reconstruction.
class P2ProgressiveTopBackdrop extends StatefulWidget {
  const P2ProgressiveTopBackdrop({
    super.key,
    required this.fullBlurEnd,
    this.reference = false,
    this.compact = false,
    this.strength = 1,
  });
  final double fullBlurEnd;

  /// Fade by changing the Gaussian/tint themselves, without an opacity
  /// saveLayer that would isolate the backdrop from the cover behind it.
  final double strength;

  /// Small, clipped demonstrations use a direct Gaussian pair. The packed
  /// working planes need the larger canvas available to full-page headers.
  final bool compact;

  /// Dense kernel control used only by the standalone comparison harness.
  @visibleForTesting
  final bool reference;
  @override
  State<P2ProgressiveTopBackdrop> createState() => _TopBackdropState();
}

class _TopBackdropState extends State<P2ProgressiveTopBackdrop> {
  static Future<List<ui.FragmentProgram>>? _programs;
  final _geometry = _TopGeometry();
  final _filterMemo = _TopFilterMemo();
  final _compatibilityKey = BackdropKey();
  ui.FragmentShader? _prefilter, _vertical, _horizontal;
  ui.Image? _samplingImage;
  bool _loading = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loading &&
        ui.ImageFilter.isShaderFilterSupported &&
        P2EffectsScope.qualityOf(context) == GaussianQuality.high) {
      _loading = true;
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final programs = await (_programs ??= Future.wait([
        ui.FragmentProgram.fromAsset('shaders/top_gaussian_pre.frag'),
        ui.FragmentProgram.fromAsset('shaders/top_gaussian_vertical.frag'),
        ui.FragmentProgram.fromAsset('shaders/top_gaussian_horizontal.frag'),
      ]));
      if (!mounted) return;
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(Colors.transparent, ui.BlendMode.src);
      final picture = recorder.endRecording();
      final ui.Image image;
      try {
        image = await picture.toImage(1, 1);
      } finally {
        picture.dispose();
      }
      if (!mounted) {
        image.dispose();
        return;
      }
      _samplingImage = image;
      _prefilter = programs[0].fragmentShader();
      _vertical = programs[1].fragmentShader();
      _horizontal = programs[2].fragmentShader();
      for (final shader in [_prefilter!, _vertical!, _horizontal!]) {
        shader.setImageSampler(0, image, filterQuality: ui.FilterQuality.low);
      }
      setState(() {});
    } catch (error) {
      debugPrint('Top Gaussian compatibility renderer: $error');
    }
  }

  @override
  void dispose() {
    _prefilter?.dispose();
    _vertical?.dispose();
    _horizontal?.dispose();
    _samplingImage?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final isolated = P2BackdropIsolation.activeOf(context);
    final samplingSuspended = P2BackdropSampling.suspendedOf(context);
    final material = P2EffectsScope.materialOf(context);
    final tint = Color.lerp(
      Theme.of(context).scaffoldBackgroundColor,
      P2Palette.of(context).inset,
      .35,
    )!;
    final strength = widget.strength.clamp(0.0, 1.0);
    final opacity =
        (dark ? material.darkTopOpacity : material.lightTopOpacity) * strength;
    final sigma = P2EffectsScope.sigmaOf(context, 12) * strength;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return ExcludeSemantics(
      child: IgnorePointer(
        child: ClipRect(
          key: const Key('p2-top-blur'),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final height = constraints.maxHeight;
              final Widget backdrop;
              if (strength <= .001 ||
                  isolated ||
                  const bool.fromEnvironment('TOP_NO_BLUR') ||
                  height <= 0) {
                backdrop = const SizedBox.expand();
              } else if (samplingSuspended ||
                  (P2EffectsScope.qualityOf(context) ==
                          GaussianQuality.standard &&
                      !widget.reference)) {
                backdrop = _StandardTopOpacity(
                  fullEnd: widget.fullBlurEnd,
                  sigma: sigma,
                );
              } else if (_prefilter != null &&
                  _vertical != null &&
                  _horizontal != null &&
                  height * ratio >= 8) {
                final plan = P2TopKernelPlan.create(
                  width: constraints.maxWidth,
                  height: height,
                  fullEnd: widget.fullBlurEnd,
                  sigma: sigma,
                  ratio: ratio,
                  quality: P2EffectsScope.qualityOf(context),
                );
                backdrop = _TopPaintBounds(
                  geometry: _geometry,
                  child: BackdropFilter(
                    key: const Key('p2-top-gaussian-pair'),
                    // The packed filter returns transparent pixels outside its
                    // valid plane. With fractional clips, src replaces real
                    // content with that transparency and exposes a black seam.
                    // srcOver is identical on the opaque Gaussian interior.
                    blendMode: ui.BlendMode.srcOver,
                    filterConfig: _TopGaussianPair(
                      _prefilter!,
                      _vertical!,
                      _horizontal!,
                      _geometry,
                      ratio,
                      plan,
                      _filterMemo,
                      widget.reference ||
                          widget.compact ||
                          const bool.fromEnvironment('TOP_REFERENCE'),
                    ),
                    child: const SizedBox.expand(),
                  ),
                );
              } else {
                // Existing bounded compatibility path for non-Impeller renderers.
                final pixels = (height * ratio).ceil();
                final count = math.max(1, math.min(8, pixels));
                backdrop = BackdropGroup(
                  backdropKey: _compatibilityKey,
                  child: Stack(
                    key: const Key('p2-top-blur-radius'),
                    children: List.generate(count, (i) {
                      final top = (pixels * i / count).round() / ratio;
                      final bottom = (pixels * (i + 1) / count).round() / ratio;
                      final localSigma =
                          sigma *
                          p2TopBlurStrength(
                            (top + bottom) * .5,
                            widget.fullBlurEnd,
                            height,
                          );
                      if (bottom <= top || localSigma < .12) {
                        return const SizedBox.shrink();
                      }
                      return Positioned(
                        left: 0,
                        right: 0,
                        top: top,
                        height: bottom - top,
                        child: ClipRect(
                          child: BackdropFilter.grouped(
                            blendMode: ui.BlendMode.srcOver,
                            filter: ui.ImageFilter.blur(
                              sigmaX: localSigma,
                              sigmaY: localSigma,
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      );
                    }),
                  ),
                );
              }
              return Stack(
                fit: StackFit.expand,
                children: [
                  backdrop,
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: List.generate(17, (i) => i / 16),
                        colors: List.generate(
                          17,
                          (i) => tint.withValues(
                            alpha: opacity * p2TopTintStrength(i / 16, 1),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Standard quality deliberately fades a constant native Gaussian via alpha.
/// It does not run the three-pass spatially varying Gaussian renderer.
class _StandardTopOpacity extends StatefulWidget {
  const _StandardTopOpacity({required this.fullEnd, required this.sigma});
  final double fullEnd, sigma;
  @override
  State<_StandardTopOpacity> createState() => _StandardTopOpacityState();
}

class _StandardTopOpacityState extends State<_StandardTopOpacity> {
  static Future<ui.FragmentProgram>? _program;
  final geometry = _TopGeometry();
  final memo = _TopFilterMemo();
  ui.FragmentShader? shader;
  ui.Image? samplingImage;
  @override
  void initState() {
    super.initState();
    if (ui.ImageFilter.isShaderFilterSupported) _load();
  }

  Future<void> _load() async {
    try {
      final program = await (_program ??= ui.FragmentProgram.fromAsset(
        'shaders/top_blur_fade.frag',
      ));
      if (!mounted) return;
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(Colors.transparent, ui.BlendMode.src);
      final picture = recorder.endRecording();
      final image = await picture.toImage(1, 1);
      picture.dispose();
      if (!mounted) {
        image.dispose();
        return;
      }
      samplingImage = image;
      shader = program.fragmentShader()
        ..setImageSampler(0, image, filterQuality: ui.FilterQuality.low);
      setState(() {});
    } catch (error) {
      debugPrint('Standard top opacity compatibility renderer: $error');
    }
  }

  @override
  void dispose() {
    shader?.dispose();
    samplingImage?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    key: const Key('p2-top-standard-opacity'),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final ratio = MediaQuery.devicePixelRatioOf(context);
        final fade = P2BackdropSampling.suspendedOf(context) ? null : shader;
        if (fade != null) {
          return _TopPaintBounds(
            geometry: geometry,
            child: BackdropFilter(
              blendMode: ui.BlendMode.srcOver,
              filterConfig: _StandardOpacityFilter(
                fade,
                geometry,
                memo,
                ratio,
                widget.sigma,
                widget.fullEnd,
                constraints.maxHeight,
              ),
              child: const SizedBox.expand(),
            ),
          );
        }
        // Native fallback masks the filter result in a composited layer.
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) {
            final start = (widget.fullEnd / constraints.maxHeight).clamp(
              0.0,
              .99999,
            );
            return LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [
                0,
                start,
                start + (1 - start) * .25,
                start + (1 - start) * .5,
                start + (1 - start) * .75,
                1,
              ],
              colors: const [
                Colors.white,
                Colors.white,
                Color(0xd7ffffff),
                Color(0x80ffffff),
                Color(0x28ffffff),
                Colors.transparent,
              ],
            ).createShader(rect);
          },
          child: BackdropFilter(
            blendMode: ui.BlendMode.src,
            filter: ui.ImageFilter.blur(
              sigmaX: widget.sigma,
              sigmaY: widget.sigma,
              tileMode: ui.TileMode.clamp,
            ),
            child: const SizedBox.expand(),
          ),
        );
      },
    ),
  );
}

class _StandardOpacityFilter implements ImageFilterConfig {
  const _StandardOpacityFilter(
    this.shader,
    this.geometry,
    this.memo,
    this.ratio,
    this.sigma,
    this.fullEnd,
    this.height,
  );
  final ui.FragmentShader shader;
  final _TopGeometry geometry;
  final _TopFilterMemo memo;
  final double ratio, sigma, fullEnd, height;
  @override
  ui.ImageFilter? get filter => null;
  @override
  String get debugShortDescription => 'nativeGaussianOpacityFade';
  @override
  ui.ImageFilter resolve(ImageFilterContext context) {
    final values = [
      context.bounds.top * ratio,
      fullEnd * ratio,
      height * ratio,
      sigma,
    ];
    if (memo.matches(values)) return memo.filter!;
    shader
      ..setFloat(2, values[0])
      ..setFloat(3, values[1])
      ..setFloat(4, values[2]);
    final result = ui.ImageFilter.compose(
      inner: ui.ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: ui.TileMode.clamp,
      ),
      outer: ui.ImageFilter.shader(shader),
    );
    memo
      ..values = values
      ..filter = result;
    return result;
  }
}

class _TopGaussianPair implements ImageFilterConfig {
  const _TopGaussianPair(
    this.prefilter,
    this.vertical,
    this.horizontal,
    this.geometry,
    this.ratio,
    this.plan,
    this.memo,
    this.reference,
  );
  final ui.FragmentShader prefilter, vertical, horizontal;
  final _TopGeometry geometry;
  final double ratio;
  final P2TopKernelPlan plan;
  final _TopFilterMemo memo;
  final bool reference;
  @override
  ui.ImageFilter? get filter => null;
  @override
  String get debugShortDescription => 'continuousGaussianWorkingPlanes';
  @override
  ui.ImageFilter resolve(ImageFilterContext context) {
    // Image-filter coordinates belong to the current paint/snapshot frame.
    // A retained route layer can move without repainting this child. Baking
    // localToGlobal into the filter keeps a stale slide offset after arrival.
    final bounds = context.bounds;
    final values = <double>[
      bounds.left * ratio,
      bounds.top * ratio,
      plan.widthPixels.toDouble(),
      plan.heightPixels.toDouble(),
      plan.fullEnd,
      plan.sigma,
      plan.tailStart.toDouble(),
      plan.lowWidth.toDouble(),
      plan.lowHeight.toDouble(),
      reference ? 1 : 0,
      plan.prefilter.toDouble(),
    ];
    if (memo.matches(values)) return memo.filter!;
    final sx = plan.lowWidth / plan.widthPixels;
    final sy = plan.lowHeight / plan.heightPixels;
    final tailSigma = plan.sigmaAt(plan.tailStart.toDouble());
    final tailHalo = (3 * tailSigma).ceil() + 2;
    final preVariance = plan.prefilter == 0 ? .478 : 1.367;
    final cached = <double>[
      plan.haloPixels.toDouble(),
      plan.lowPlaneWidth.toDouble(),
      plan.lowPlaneHeight.toDouble(),
      tailSigma,
      tailHalo.toDouble(),
      plan.lowPlaneHeight + 2.0,
      plan.fineSourceRows.toDouble(),
      plan.tailStart - tailHalo.toDouble(),
      preVariance + (1 / (sx * sx) - 1) / 6,
      preVariance + (1 / (sy * sy) - 1) / 6,
      sx,
      sy,
    ];
    for (final shader in [prefilter, vertical, horizontal]) {
      final isVertical = identical(shader, vertical);
      final isPrefilter = identical(shader, prefilter);
      shader
        ..setFloat(2, bounds.left * ratio)
        ..setFloat(3, bounds.top * ratio)
        ..setFloat(4, plan.widthPixels.toDouble())
        ..setFloat(5, plan.heightPixels.toDouble())
        ..setFloat(6, plan.fullEnd)
        ..setFloat(7, plan.sigma)
        ..setFloat(8, isVertical || isPrefilter ? 0 : 1)
        ..setFloat(9, isVertical ? 1 : 0)
        ..setFloat(10, plan.tailStart.toDouble())
        ..setFloat(11, 2)
        ..setFloat(12, plan.lowWidth.toDouble())
        ..setFloat(13, plan.lowHeight.toDouble())
        ..setFloat(14, 3)
        ..setFloat(15, reference ? 1 : 0)
        ..setFloat(16, plan.prefilter.toDouble());
      for (var i = 0; i < cached.length; i++) {
        shader.setFloat(17 + i, cached[i]);
      }
    }
    final filter = ui.ImageFilter.compose(
      inner: ui.ImageFilter.compose(
        inner: ui.ImageFilter.shader(prefilter),
        outer: ui.ImageFilter.shader(vertical),
      ),
      outer: ui.ImageFilter.shader(horizontal),
    );
    memo.values = values;
    memo.filter = filter;
    return filter;
  }
}

/// Retains filter configuration, never captured pixels. Unchanged geometry and
/// settings avoid native wrapper churn while the backdrop remains live.
class _TopFilterMemo {
  List<double>? values;
  ui.ImageFilter? filter;
  bool matches(List<double> next) {
    final old = values;
    if (filter == null || old == null || old.length != next.length) {
      return false;
    }
    for (var i = 0; i < next.length; i++) {
      if (old[i] != next[i]) return false;
    }
    return true;
  }
}

class _TopGeometry {
  Rect bounds = Rect.zero;
}

class _TopPaintBounds extends SingleChildRenderObjectWidget {
  const _TopPaintBounds({required this.geometry, required super.child});
  final _TopGeometry geometry;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTopBounds(geometry);
  @override
  void updateRenderObject(BuildContext context, _RenderTopBounds renderObject) {
    renderObject.geometry = geometry;
    renderObject.markNeedsPaint();
  }
}

class _RenderTopBounds extends RenderProxyBox {
  _RenderTopBounds(this.geometry);
  _TopGeometry geometry;
  @override
  void paint(PaintingContext context, Offset offset) {
    geometry.bounds = localToGlobal(Offset.zero) & size;
    super.paint(context, offset);
  }
}
