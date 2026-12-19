import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import 'p2_effects.dart';
import 'p2_scroll.dart';

/// Only presentation state; form data and persistence stay in the existing page.
class P2FormSheetController extends ChangeNotifier {
  Object? _owner;
  double _progress = 0;
  bool _disposed = false;
  double get progress => _progress;
  bool get isActive => _owner != null;
  bool _attach(Object owner) {
    if (_disposed || isActive) return false;
    _owner = owner;
    notifyListeners();
    return true;
  }

  void _update(Object owner, double value) {
    if (_disposed || !identical(owner, _owner)) return;
    final next = value.clamp(0.0, 1.0);
    if (next == _progress) return;
    _progress = next;
    notifyListeners();
  }

  void _detach(Object owner) {
    if (_disposed || !identical(owner, _owner)) return;
    _owner = null;
    _progress = 0;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _owner = null;
    super.dispose();
  }
}

/// A stable child tree retains the timetable's scroll position during motion.
class P2FormSheetHost extends StatefulWidget {
  const P2FormSheetHost({
    super.key,
    required this.controller,
    required this.child,
    this.onMotion,
  });
  final P2FormSheetController controller;
  final Widget child;
  final VoidCallback? onMotion;
  @override
  State<P2FormSheetHost> createState() => _FormSheetHostState();
}

class _FormSheetHostState extends State<P2FormSheetHost> {
  void _motion() => widget.onMotion?.call();
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_motion);
  }

  @override
  void didUpdateWidget(P2FormSheetHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_motion);
      widget.controller.addListener(_motion);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_motion);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    child: RepaintBoundary(child: widget.child),
    builder: (context, page) {
      final progress = widget.controller.progress.clamp(0.0, 1.0);
      final enabled = P2EffectsScope.enabledOf(context);
      return Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: Theme.of(context).scaffoldBackgroundColor),
          Transform.scale(
            key: const Key('p2-form-background-scale'),
            scale: 1 - .08 * progress,
            child: ClipRRect(
              key: const Key('p2-form-background-clip'),
              borderRadius: BorderRadius.circular(28 * progress),
              child: ImageFiltered(
                key: const Key('p2-form-background-live-blur'),
                enabled: enabled && progress > .001,
                imageFilter: ui.ImageFilter.blur(
                  sigmaX: 10 * progress,
                  sigmaY: 10 * progress,
                  tileMode: TileMode.clamp,
                ),
                child: IgnorePointer(
                  ignoring: widget.controller.isActive,
                  child: ExcludeSemantics(
                    excluding: widget.controller.isActive,
                    child: P2BackdropSampling(
                      suspended: progress > .001 && progress < .999,
                      child: page!,
                    ),
                  ),
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: ColoredBox(
              color: Colors.black.withValues(alpha: .10 * progress),
            ),
          ),
        ],
      );
    },
  );
}

Future<T?> showP2FormSheet<T>({
  required BuildContext context,
  required P2FormSheetController background,
  required WidgetBuilder builder,
  required String label,
  bool expandedHandle = false,
}) async {
  if (!context.mounted) return null;
  final route = _FormSheetRoute<T>(
    background: background,
    builder: builder,
    label: label,
    expandedHandle: expandedHandle,
    reduced: MediaQuery.disableAnimationsOf(context),
    dismissLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  );
  if (!background._attach(route)) return null;
  try {
    final result = await Navigator.of(context).push<T>(route);
    await route.completed;
    return result;
  } finally {
    background._detach(route);
  }
}

class _FormSheetRoute<T> extends PopupRoute<T> {
  _FormSheetRoute({
    required this.background,
    required this.builder,
    required this.label,
    required this.expandedHandle,
    required this.reduced,
    required this.dismissLabel,
  });
  final P2FormSheetController background;
  final WidgetBuilder builder;
  final String label, dismissLabel;
  final bool reduced, expandedHandle;
  late final AnimationController motion;
  bool closing = false, dragging = false;
  bool _disposed = false, _allowPop = false;
  double height = 1, _rawOffset = 0;
  T? _result;
  static const _spring = SpringDescription(
    mass: 1,
    stiffness: 310,
    damping: 32,
  );
  @override
  Duration get transitionDuration => Duration.zero;
  @override
  bool get barrierDismissible => true;
  @override
  Color get barrierColor => Colors.transparent;
  @override
  String get barrierLabel => dismissLabel;
  @override
  void install() {
    super.install();
    motion = AnimationController.unbounded(vsync: navigator!, value: 0)
      ..addListener(_sync);
  }

  void _sync() => background._update(this, motion.value);
  @override
  TickerFuture didPush() {
    final push = super.didPush();
    unawaited(_to(1));
    return push;
  }

  Future<void> _to(double target, [double velocity = 0]) async {
    if (_disposed) return;
    if (reduced) {
      motion.value = target;
      return;
    }
    try {
      await motion
          .animateWith(
            SpringSimulation(
              _spring,
              motion.value,
              target,
              velocity,
              tolerance: const Tolerance(distance: .0005, velocity: .005),
            ),
          )
          .orCancel;
      if (!_disposed) motion.value = target;
    } on TickerCanceled {
      // A finger or route disposal takes ownership of the same progress.
    }
  }

  @override
  bool didPop(T? result) {
    if (_allowPop) return super.didPop(result);
    unawaited(_close(result));
    return false;
  }

  Future<void> _close(T? result, [double velocity = 0]) async {
    if (_disposed) return;
    if (result != null) _result = result;
    if (closing) return;
    closing = true;
    dragging = false;
    FocusManager.instance.primaryFocus?.unfocus();
    await _to(0, velocity);
    if (_disposed) return;
    _allowPop = true;
    if (isCurrent) {
      navigator?.pop<T>(_result);
    } else {
      navigator?.removeRoute(this, _result);
    }
  }

  void startDrag() {
    if (closing || _disposed) return;
    motion.stop();
    dragging = true;
    _rawOffset = (1 - motion.value) * height;
  }

  void dragBy(double delta) {
    if (!dragging || closing || _disposed) return;
    _rawOffset += delta;
    final offset = _rawOffset >= 0
        ? _rawOffset
        : -48 * (-_rawOffset) / (48 - _rawOffset);
    motion.value = 1 - offset / height;
  }

  void endDrag(double velocity) {
    if (!dragging || closing || _disposed) return;
    dragging = false;
    final distance = (1 - motion.value) * height;
    if (velocity > 850 || distance > height * .25) {
      unawaited(_close(null, -velocity / height));
    } else {
      unawaited(_to(1, -velocity / height));
    }
  }

  void cancelDrag() {
    if (!dragging || closing || _disposed) return;
    dragging = false;
    unawaited(_to(1));
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => _SheetView<T>(route: this);
  @override
  void dispose() {
    _disposed = true;
    motion.dispose();
    background._detach(this);
    super.dispose();
  }
}

class _SheetView<T> extends StatelessWidget {
  const _SheetView({required this.route});
  final _FormSheetRoute<T> route;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final page = route.builder(context);
    final handleHeight = route.expandedHandle ? 32.0 : 20.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final top = media.padding.top + 12;
        final baseHeight = math.max(1.0, constraints.maxHeight - top);
        route.height = baseHeight;
        return AnimatedBuilder(
          animation: route.motion,
          child: page,
          builder: (context, content) {
            final offset = (1 - route.motion.value) * baseHeight;
            final stretch = math.max(0.0, -offset).clamp(0.0, top);
            final sheetHeight = baseHeight + stretch;
            final localMedia = media.copyWith(
              size: Size(constraints.maxWidth, sheetHeight),
              padding: media.padding.copyWith(top: handleHeight),
              viewPadding: media.viewPadding.copyWith(top: handleHeight),
            );
            return ClipRect(
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: sheetHeight,
                    child: Transform.translate(
                      offset: Offset(0, math.max(0, offset)),
                      child: IgnorePointer(
                        ignoring: route.closing,
                        child: Listener(
                          onPointerCancel: (_) => route.cancelDrag(),
                          child: GestureDetector(
                            onVerticalDragStart: (_) => route.startDrag(),
                            onVerticalDragUpdate: (d) =>
                                route.dragBy(d.delta.dy),
                            onVerticalDragEnd: (d) =>
                                route.endDrag(d.velocity.pixelsPerSecond.dy),
                            onVerticalDragCancel: route.cancelDrag,
                            child: ClipRRect(
                              key: const Key('p2-form-sheet'),
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(26),
                              ),
                              child: Material(
                                color: Theme.of(context)
                                    .scaffoldBackgroundColor,
                                child: Semantics(
                                  scopesRoute: true,
                                  explicitChildNodes: true,
                                  namesRoute: true,
                                  label: route.label,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      MediaQuery(
                                        data: localMedia,
                                        child: ScrollConfiguration(
                                          // The content owns its rubber-band.
                                          // Dismissal belongs to the handle and
                                          // non-scroll surfaces, never overscroll.
                                          behavior: const P2ScrollBehavior(),
                                          child: P2BackdropSampling(
                                            suspended: offset.abs() > .001,
                                            child: content!,
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        top: 0,
                                        left: 0,
                                        right: 0,
                                        child: Semantics(
                                          label: '向下拖动关闭',
                                          onDismiss: () =>
                                              unawaited(route._close(null)),
                                          child: SizedBox(
                                            key: const Key(
                                              'p2-form-sheet-handle',
                                            ),
                                            height: handleHeight,
                                            child: Listener(
                                              behavior: HitTestBehavior.opaque,
                                              child: Padding(
                                                padding: const EdgeInsets.only(
                                                  top: 8,
                                                ),
                                                child: Align(
                                                  alignment:
                                                      Alignment.topCenter,
                                                  child: Container(
                                                    width: 36,
                                                    height: 4,
                                                    decoration: BoxDecoration(
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .onSurface
                                                          .withValues(
                                                            alpha: .22,
                                                          ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            4,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
