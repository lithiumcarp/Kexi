import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'p2_palette.dart';
import 'p2_effects.dart';
import 'p2_ui_perf.dart';
import 'r12/wallpaper_layer.dart';

/// Ordinary content stays in retained display lists; only expensive material
/// regions become temporary native-resolution textures during movement.
class P2MotionSnapshot extends StatefulWidget {
  const P2MotionSnapshot({
    super.key,
    required this.enabled,
    this.inheritMovement = true,
    this.sceneRevision,
    required this.child,
  });
  final bool enabled;
  final bool inheritMovement;
  final Object? sceneRevision;
  final Widget child;
  static bool activeOf(BuildContext context) =>
      (_SnapshotScope.of(context)?.active ?? false) ||
      (context.dependOnInheritedWidgetOfExactType<P2RouteMoving>()?.moving ??
          false);
  @override
  State<P2MotionSnapshot> createState() => _P2MotionSnapshotState();
}

class _P2MotionSnapshotState extends State<P2MotionSnapshot>
    with WidgetsBindingObserver {
  final _scene = GlobalKey();
  bool _foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted) {
      setState(() => _foreground = state == AppLifecycleState.resumed);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parent = _SnapshotScope.of(context);
    final own =
        widget.enabled &&
        _foreground &&
        !MediaQuery.disableAnimationsOf(context);
    final active =
        _foreground &&
        !MediaQuery.disableAnimationsOf(context) &&
        (own || (widget.inheritMovement && (parent?.active ?? false)));
    final palette = P2Palette.of(context);
    final wallpaper = P2WallpaperScope.of(context);
    return _SnapshotScope(
      active: active,
      scene: own ? _scene : parent?.scene ?? _scene,
      revision: (widget.sceneRevision, own ? null : parent?.revision),
      child: TickerMode(
        enabled: !active,
        child: _SceneBoundary(
          key: _scene,
          // R12: the wallpaper replaces the gradient when enabled, so a
          // captured scene texture carries the same backdrop glass samples.
          // R13: one constant tree shape. Before, toggling the wallpaper
          // swapped DecoratedBox(child) for Stack([layer, child]) and the
          // whole page subtree re-inflated; now only the backdrop leaf
          // changes and the page child keeps its element.
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              Positioned.fill(
                child: wallpaper == null
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [palette.background, palette.backgroundEnd],
                          ),
                        ),
                      )
                    : P2WallpaperLayer(wallpaper: wallpaper),
              ),
              widget.child,
            ],
          ),
        ),
      ),
    );
  }
}

class _SceneBoundary extends SingleChildRenderObjectWidget {
  const _SceneBoundary({super.key, required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _SceneRenderBoundary();
}

class _SceneRenderBoundary extends RenderRepaintBoundary {
  Future<ui.Image> capture(Rect rect, double ratio) =>
      (layer! as OffsetLayer).toImage(rect, pixelRatio: ratio);
}

class _SnapshotScope extends InheritedWidget {
  const _SnapshotScope({
    required this.active,
    required this.scene,
    required this.revision,
    required super.child,
  });
  final bool active;
  final GlobalKey scene;
  final Object? revision;
  static _SnapshotScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SnapshotScope>();
  @override
  bool updateShouldNotify(_SnapshotScope oldWidget) =>
      oldWidget.active != active ||
      oldWidget.scene != scene ||
      oldWidget.revision != revision;
}

/// Capture the final composited material rectangle, retaining original layout,
/// hit testing and semantics underneath a noninteractive texture.
class P2CachedMaterial extends StatefulWidget {
  const P2CachedMaterial({
    super.key,
    this.contentRevision,
    required this.child,
  });
  final Widget child;

  /// All geometry and content affecting this region. Null keeps conservative
  /// widget-identity invalidation for callers that have not migrated.
  final Object? contentRevision;
  @override
  State<P2CachedMaterial> createState() => _P2CachedMaterialState();
}

class _P2CachedMaterialState extends State<P2CachedMaterial>
    with WidgetsBindingObserver {
  ui.Image? _image;
  bool _queued = false, _capturing = false, _failed = false;
  bool _foreground = true;
  bool _blocked = false;
  int _generation = 0;
  _SnapshotScope? _scope;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (state != AppLifecycleState.resumed) {
      _release(); // Release immediately even while background frames are stopped.
    } else if (mounted) {
      setState(() {});
      if (_scope?.active ?? false) _captureLater();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasActive = _scope?.active ?? false;
    _scope = _SnapshotScope.of(context);
    MediaQuery.of(context);
    Theme.of(context);
    P2EffectsScope.enabledOf(context);
    // A changed source/theme/viewport must become live immediately. Avoid a
    // capture loop if content keeps changing during this same movement.
    _blocked =
        widget.contentRevision != null &&
        wasActive &&
        (_scope?.active ?? false);
    _release();
    if (_scope?.active ?? false) _captureLater();
  }

  @override
  void didUpdateWidget(P2CachedMaterial oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed = widget.contentRevision == null
        ? oldWidget.child != widget.child
        : oldWidget.contentRevision != widget.contentRevision;
    if (changed) {
      // A title/scroll handoff can change while movement is still active.
      // Paint the new live material before taking its replacement texture.
      _release();
      if (widget.contentRevision != null && (_scope?.active ?? false)) {
        _blocked = true;
      }
      _captureLater();
    }
  }

  bool get _canCapture =>
      mounted && _foreground && !_blocked && (_scope?.active ?? false);

  void _release() {
    _generation++;
    _image?.dispose();
    _image = null;
    _failed = false;
  }

  void _captureLater() {
    if (_queued || _capturing || _failed || !_canCapture || _image != null) {
      return;
    }
    _queued = true;
    WidgetsBinding.instance.ensureVisualUpdate();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _queued = false;
      if (!_canCapture || _image != null) return;
      final scene = _scope!.scene.currentContext?.findRenderObject();
      final region = context.findRenderObject();
      if (scene is! _SceneRenderBoundary ||
          region is! RenderBox ||
          !scene.hasSize ||
          !region.hasSize ||
          scene.debugNeedsPaint) {
        _failed = true; // Use live rendering without retry timers.
        return;
      }
      final generation = _generation;
      _capturing = true;
      try {
        final ratio = MediaQuery.devicePixelRatioOf(context);
        final origin = region.localToGlobal(Offset.zero, ancestor: scene);
        final rect = origin & region.size;
        // Wait for GPU rasterization to complete, not a deferred scene replay.
        // The future never calls toByteData or transfers pixels back to the CPU.
        final image = await scene.capture(rect, ratio);
        P2UiPerf.capture(image.width, image.height);
        if (!_canCapture || generation != _generation) {
          image.dispose();
          return;
        }
        if (const bool.fromEnvironment('MOTION_TRACE')) {
          debugPrint('MOTION_CAPTURE ${image.width}x${image.height}');
        }
        setState(() => _image = image);
      } catch (_) {
        if (mounted && generation == _generation) _failed = true;
      } finally {
        _capturing = false;
        // Invalidation never starts a second GPU capture in parallel. Once the
        // obsolete image is released, capture only the latest painted state.
        if (mounted && generation != _generation) _captureLater();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cached = (_scope?.active ?? false) && _image != null;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Opacity(
          opacity: cached ? 0 : 1,
          alwaysIncludeSemantics: true,
          child: widget.child,
        ),
        if (cached)
          Positioned.fill(
            child: IgnorePointer(
              child: RawImage(
                key: const Key('p2-material-snapshot'),
                image: _image,
                fit: BoxFit.fill,
                filterQuality: FilterQuality.low,
              ),
            ),
          ),
      ],
    );
  }
}

/// R12d: set while a whole route is held as one texture during its
/// transition, so per-frame reveal effects inside it stay still (otherwise
/// every frame would force a fresh capture).
class P2RouteMoving extends InheritedWidget {
  const P2RouteMoving({super.key, required this.moving, required super.child});
  final bool moving;
  @override
  bool updateShouldNotify(P2RouteMoving oldWidget) =>
      oldWidget.moving != moving;
}
