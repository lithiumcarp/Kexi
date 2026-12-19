import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'p2_effects.dart';
import 'p2_haptics.dart';

import 'p2_store.dart';
import 'p2_popup_motion.dart';

void showP2Saved(BuildContext context, P2Store store) {
  showP2SavedWithMessenger(
    ScaffoldMessenger.of(context),
    store.saveMessage,
    MediaQuery.paddingOf(context).bottom,
    undo: store.saveUndo,
  );
}

void showP2SavedWithMessenger(
  ScaffoldMessengerState messenger,
  String message,
  double bottom, {
  Future<void> Function()? undo,
}) {
  if (!messenger.mounted) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      action: undo == null
          ? null
          : SnackBarAction(label: '撤销', onPressed: () => undo()),
      behavior: SnackBarBehavior.floating,
      duration: Duration(seconds: undo == null ? 2 : 5),
      margin: EdgeInsets.fromLTRB(20, 0, 20, 94 + bottom),
    ),
  );
}

/// Shared timings: responsive departure, gentle arrival, no overshooting text.
abstract final class P2Motion {
  static const enter = Duration(milliseconds: 240);
  static const exit = Duration(milliseconds: 180);
  static const panel = Duration(milliseconds: 300);
  static const settle = Duration(milliseconds: 320);
  static const arrival = Cubic(0.22, 1, 0.36, 1);
  static const departure = Cubic(0.4, 0, 1, 1);
  static const glide = Cubic(0.4, 0, 0.2, 1);

  /// M3 emphasized-decelerate: long soft landing for page arrivals.
  static const emphasized = Cubic(0.05, 0.7, 0.1, 1);
}

/// Keep the grid opaque and mount one week only. The surrounding reveal owns
/// vertical layout motion; this small horizontal arrival never shows a blank.
class P2WeekMotion extends StatefulWidget {
  const P2WeekMotion({
    super.key,
    required this.week,
    required this.direction,
    required this.child,
  });
  final int week, direction;
  final Widget child;
  @override
  State<P2WeekMotion> createState() => _P2WeekMotionState();
}

class _P2WeekMotionState extends State<P2WeekMotion>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: P2Motion.enter,
    value: 1,
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = 1;
    }
  }

  @override
  void didUpdateWidget(P2WeekMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.week != widget.week) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _motion.value = 1;
      } else {
        _motion.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _motion,
    child: widget.child,
    builder: (context, child) => Transform.translate(
      offset: Offset(
        widget.direction * 8 * (1 - P2Motion.arrival.transform(_motion.value)),
        0,
      ),
      child: child,
    ),
  );
}

/// Only one content tree is mounted. New requests replace the pending target,
/// including when the user changes direction during an unfinished transition.
class P2ContentTransition extends StatefulWidget {
  const P2ContentTransition({
    super.key,
    required this.identity,
    required this.child,
    this.direction = 1,
    this.distance = 12,
    this.axis = Axis.horizontal,
    this.blurSigma = 0,
  });
  final Object identity;
  final Widget child;
  final int direction;
  final double distance;
  final Axis axis;
  final double blurSigma;
  @override
  State<P2ContentTransition> createState() => _P2ContentTransitionState();
}

class _P2ContentTransitionState extends State<P2ContentTransition>
    with SingleTickerProviderStateMixin {
  late Object _shownId = widget.identity;
  late Widget _shown = widget.child;
  int _direction = 1;
  bool _leaving = false;
  double _opacityFrom = 1;
  double _opacityTo = 1;
  double _offsetFrom = 0;
  double _offsetTo = 0;
  Curve _curve = P2Motion.arrival;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: 1,
    duration: P2Motion.enter,
    reverseDuration: P2Motion.exit,
  )..addStatusListener(_status);

  double get _progress => _curve.transform(_controller.value);
  double get _opacity => _opacityFrom + (_opacityTo - _opacityFrom) * _progress;
  double get _offset => _offsetFrom + (_offsetTo - _offsetFrom) * _progress;

  void _animate({required bool leaving}) {
    final opacity = _opacity;
    final offset = _offset;
    _controller.stop();
    _opacityFrom = opacity;
    _offsetFrom = offset;
    _opacityTo = leaving ? 0 : 1;
    _offsetTo = leaving ? -_direction * widget.distance : 0;
    _leaving = leaving;
    _curve = leaving ? P2Motion.departure : P2Motion.arrival;
    _controller.duration = leaving ? P2Motion.exit : P2Motion.enter;
    _controller.forward(from: 0);
  }

  void _status(AnimationStatus status) {
    if (status == AnimationStatus.completed && _leaving && mounted) {
      setState(() {
        _shownId = widget.identity;
        _shown = widget.child;
        _direction = widget.direction;
        _leaving = false;
        _opacityFrom = 0;
        _opacityTo = 1;
        _offsetFrom = _direction * widget.distance;
        _offsetTo = 0;
        _curve = P2Motion.arrival;
      });
      _controller.duration = P2Motion.enter;
      _controller.forward(from: 0);
    }
  }

  void _sync() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _shownId = widget.identity;
      _shown = widget.child;
      _leaving = false;
      _opacityFrom = _opacityTo = 1;
      _offsetFrom = _offsetTo = 0;
      _controller.value = 1;
    } else if (widget.identity == _shownId) {
      _shown = widget.child;
      if (_leaving) _animate(leaving: false);
    } else if (!_leaving) {
      _direction = widget.direction;
      _animate(leaving: true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant P2ContentTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, child) {
      final sigma = MediaQuery.disableAnimationsOf(context)
          ? 0.0
          : widget.blurSigma * (1 - _opacity.clamp(0.0, 1.0));
      Widget content = Transform.translate(
        offset: widget.axis == Axis.vertical
            ? Offset(0, _offset)
            : Offset(_offset, 0),
        child: KeyedSubtree(key: ValueKey(_shownId), child: _shown),
      );
      if (widget.blurSigma > 0) {
        content = ImageFiltered(
          enabled: sigma > 0,
          imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: content,
        );
      }
      return IgnorePointer(
        ignoring: _leaving,
        child: ExcludeSemantics(
          excluding: _leaving,
          child: Opacity(opacity: _opacity.clamp(0.0, 1.0), child: content),
        ),
      );
    },
  );
}

/// Keep the panel's single content alive until the closing animation ends.
class P2Reveal extends StatefulWidget {
  const P2Reveal({super.key, required this.open, required this.child});
  final bool open;
  final Widget child;
  @override
  State<P2Reveal> createState() => _P2RevealState();
}

class _P2RevealState extends State<P2Reveal>
    with SingleTickerProviderStateMixin {
  late Widget _content = widget.child;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: P2Motion.panel,
    reverseDuration: const Duration(milliseconds: 200),
    value: widget.open ? 1 : 0,
  );
  void _sync() {
    if (widget.open) _content = widget.child;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = widget.open ? 1 : 0;
    } else if (widget.open) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant P2Reveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, child) {
      if (_controller.value == 0) return const SizedBox(width: double.infinity);
      final progress = P2Motion.arrival.transform(_controller.value);
      return IgnorePointer(
        ignoring: !widget.open,
        child: ExcludeSemantics(
          excluding: !widget.open,
          child: ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: progress,
              child: Opacity(opacity: progress, child: _content),
            ),
          ),
        ),
      );
    },
  );
}

class P2LiveBackdrop extends StatelessWidget {
  const P2LiveBackdrop({
    super.key,
    required this.animation,
    this.filterKey,
    this.sigma = 10,
    this.dim = 0.18,
    this.animateBlur = true,
  });
  final Animation<double> animation;
  final Key? filterKey;
  final double sigma;
  final double dim;
  final bool animateBlur;
  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (!P2EffectsScope.enabledOf(context)) {
      return IgnorePointer(
        child: ColoredBox(
          key: const Key('p2-modal-opaque'),
          color: dark ? const Color(0xFF1C201E) : const Color(0xFFF3F8FF),
        ),
      );
    }
    final effectiveSigma = P2EffectsScope.sigmaOf(context, sigma);
    final effectiveDim = P2EffectsScope.opacityOf(context, dim);
    final fixedFilter = animateBlur
        ? null
        : ImageFilter.blur(sigmaX: effectiveSigma, sigmaY: effectiveSigma);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, child) {
          final p = reduced ? 1.0 : P2Motion.glide.transform(animation.value);
          // No Opacity/saveLayer around the filter. Dialogs retain one radius;
          // the tint can still ease in without rebuilding its Gaussian filter.
          return ClipRect(
            child: BackdropFilter(
              key: filterKey,
              enabled: !reduced && p > 0.001,
              filter:
                  fixedFilter ??
                  ImageFilter.blur(
                    sigmaX: p * effectiveSigma,
                    sigmaY: p * effectiveSigma,
                  ),
              child: ColoredBox(
                color: (dark ? Colors.black : const Color(0xFF173355))
                    .withValues(alpha: p * effectiveDim),
              ),
            ),
          );
        },
      ),
    );
  }
}

Future<T?> showP2Dialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  final reduced = MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context, rootNavigator: true).push<T>(
    P2PopupRoute<T>(
      reducedMotion: reduced,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      // The route retains this tree. Animation widgets update their render
      // transforms without rebuilding the dialog's backdrop on every route tick.
      pageBuilder: (context, animation, secondary) {
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: P2LiveBackdrop(
                animation: animation,
                filterKey: const Key('p2-dialog-blur'),
                sigma: 8,
                dim: 0.25,
                animateBlur: false,
              ),
            ),
            P2PopupMotion(
              animation: animation,
              compact: true,
              fade: true,
              child: builder(context),
            ),
          ],
        );
      },
      transitionBuilder: (context, animation, secondary, child) => child,
    ),
  );
}

class P2PageTransitions extends PageTransitionsBuilder {
  const P2PageTransitions({this.predictiveBack = false});

  final bool predictiveBack;

  static const _entryCurve = Cubic(.28, .62, .24, 1);
  static const _exitCurve = Cubic(.36, .04, .36, 1);
  static final _curves = Expando<CurvedAnimation>('p2-route-curve');
  static Animation<double> _curved(Animation<double> parent) =>
      _curves[parent] ??= CurvedAnimation(
        parent: parent,
        curve: _entryCurve,
        reverseCurve: _exitCurve.flipped,
      );

  @override
  Duration get transitionDuration => const Duration(milliseconds: 420);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 350);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    Widget buildTransit(BuildContext context) {
      // Predictive back follows the system's progress directly.
      final gesture = predictiveBack && route.popGestureInProgress;
      // R12f: buildTransitions runs on EVERY frame of a transition (the
      // modal scope rebuilds on its animations). A CurvedAnimation made
      // here per frame registered a status listener on the route's
      // controller each frame and was never disposed; cache one per
      // parent animation instead.
      final primary = gesture ? animation : _curved(animation);
      final secondary = gesture
          ? secondaryAnimation
          : _curved(secondaryAnimation);
      return _P2RouteTransit(
        animation: primary,
        secondary: secondary,
        // R12f: snapshot during the predictive-back gesture as well. The
        // device pops by swipe almost always, and that path drew both the
        // page and the shell (every blur and glass layer) live per frame:
        // the remaining 返回卡顿 after R12d (probe: 0 snapshots on gesture).
        allowSnapshotting: route.allowSnapshotting,
        child: child,
      );
    }

    // With no predictive gesture observer, Flutter handles a committed edge
    // swipe through its ordinary system-back path.
    return predictiveBack
        ? _P2BackGesture(route: route, builder: buildTransit)
        : buildTransit(context);
  }
}

/// Forwards Android 14+ predictive-back events to the route (same contract as
/// Flutter's private _PredictiveBackGestureDetector).
class _P2BackGesture extends StatefulWidget {
  const _P2BackGesture({required this.route, required this.builder});
  final PageRoute<dynamic> route;
  final WidgetBuilder builder;
  @override
  State<_P2BackGesture> createState() => _P2BackGestureState();
}

class _P2BackGestureState extends State<_P2BackGesture>
    with WidgetsBindingObserver {
  bool _active = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    final route = widget.route;
    if (backEvent.isButtonEvent ||
        !route.isCurrent ||
        !route.popGestureEnabled) {
      return false;
    }
    _active = true;
    route.handleStartBackGesture(progress: 1 - backEvent.progress);
    setState(() {});
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (!_active) return;
    final progress = backEvent.progress.clamp(0.0, 1.0);
    widget.route.handleUpdateBackGestureProgress(progress: 1 - progress);
  }

  @override
  void handleCancelBackGesture() {
    if (!_active) return;
    _active = false;
    widget.route.handleCancelBackGesture();
  }

  @override
  void handleCommitBackGesture() {
    if (!_active) return;
    _active = false;
    // Flutter's TransitionRoute commit restarts the reverse from 1.0 (made
    // for its own two-phase predictive transition), which snapped the page
    // back open and replayed the whole exit: the device-reported 卡顿 and
    // delay. Pop from where the finger left it instead.
    final route = widget.route;
    final navigator = route.navigator;
    P2HapticScope.selection(context);
    if (navigator == null || !route.isCurrent) {
      route.handleCommitBackGesture();
      return;
    }
    navigator.pop();
    final animation = route.animation;
    if (animation != null && animation.isAnimating) {
      late final AnimationStatusListener done;
      done = (status) {
        if (status.isAnimating) return;
        animation.removeStatusListener(done);
        navigator.didStopUserGesture();
      };
      animation.addStatusListener(done);
    } else {
      navigator.didStopUserGesture();
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

class _P2RouteTransit extends StatelessWidget {
  const _P2RouteTransit({
    required this.animation,
    required this.secondary,
    required this.allowSnapshotting,
    required this.child,
  });
  final Animation<double> animation, secondary;
  final bool allowSnapshotting;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final distance = math.min(MediaQuery.sizeOf(context).width * .20, 80.0);
    final direction = Directionality.of(context) == TextDirection.ltr ? 1 : -1;
    return AnimatedBuilder(
      animation: Listenable.merge([animation, secondary]),
      child: child,
      builder: (context, child) {
        final v = animation.value.clamp(0.0, 1.0);
        final behind = secondary.value.clamp(0.0, 1.0);
        final moving = (v > 0 && v < 1) || (behind > 0 && behind < 1);
        final isolated = v < 1 || behind > 0;
        final reveal = Curves.easeOutQuart.transform((v / .62).clamp(0.0, 1.0));
        return Stack(
          fit: StackFit.expand,
          children: [
            // The translated page owns an opaque surface. Only its content
            // fades over that surface, so the previous title cannot show
            // through. Capture starts after backdrop consumers see isolation.
            ClipRect(
              clipper: _RouteReveal(reveal, direction),
              child: Transform.translate(
                offset: Offset(
                  direction * (distance * (1 - v) - 12 * behind),
                  0,
                ),
                child: ColoredBox(
                  color: bg,
                  child: Opacity(
                    opacity: Curves.easeOutCubic.transform(
                      (v / .54).clamp(0.0, 1.0),
                    ),
                    child: _RouteSnapshot(
                      enabled: allowSnapshotting && moving,
                      child: P2BackdropIsolation(
                        active: isolated,
                        child: child!,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: .065 * behind),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RouteReveal extends CustomClipper<Rect> {
  const _RouteReveal(this.visible, this.direction);
  final double visible;
  final int direction;

  @override
  Rect getClip(Size size) {
    final edge = size.width * visible;
    return direction == 1
        ? Rect.fromLTRB(size.width - edge, 0, size.width, size.height)
        : Rect.fromLTWH(0, 0, edge, size.height);
  }

  @override
  bool shouldReclip(_RouteReveal old) =>
      visible != old.visible || direction != old.direction;
}

class P2PressFeedback extends StatefulWidget {
  const P2PressFeedback({super.key, required this.child});
  final Widget child;
  @override
  State<P2PressFeedback> createState() => _P2PressFeedbackState();
}

class _P2PressFeedbackState extends State<P2PressFeedback> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => setState(() => _pressed = true),
    onPointerUp: (_) => setState(() => _pressed = false),
    onPointerCancel: (_) => setState(() => _pressed = false),
    child: AnimatedScale(
      scale: _pressed ? 0.99 : 1,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : Duration(milliseconds: _pressed ? 90 : 180),
      curve: P2Motion.arrival,
      child: widget.child,
    ),
  );
}

class P2SavePulse extends StatefulWidget {
  const P2SavePulse({super.key, required this.child, required this.sequence});
  final Widget child;
  final int sequence;
  @override
  State<P2SavePulse> createState() => _P2SavePulseState();
}

class _P2SavePulseState extends State<P2SavePulse>
    with SingleTickerProviderStateMixin {
  int _played = 0;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
    value: 1,
  );
  void _playIfVisible() {
    if (widget.sequence == 0 || MediaQuery.disableAnimationsOf(context)) {
      _played = widget.sequence;
      _controller.stop();
      _controller.value = 1;
      return;
    }
    final visible = ModalRoute.isCurrentOf(context) ?? true;
    if (widget.sequence != _played && visible) {
      _played = widget.sequence;
      _controller.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _playIfVisible();
  }

  @override
  void didUpdateWidget(covariant P2SavePulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    _playIfVisible();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (context, child) {
      final p = _controller.value;
      final glow = p < 0.18
          ? P2Motion.arrival.transform(p / 0.18)
          : 1 - P2Motion.glide.transform(((p - 0.18) / 0.82).clamp(0.0, 1.0));
      return Stack(
        children: [
          child!,
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF80ACF0).withValues(alpha: glow * 0.12),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF5489DE)
                        .withValues(alpha: glow * 0.75),
                    width: 1.4,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// R12b: one-shot entrance for list items: fades in and rises 14 px with a
/// soft spring, staggered by [index]. Plays once per mount; reduce-motion and
/// widget tests that pump a single frame still end at rest.
class P2EntryStagger extends StatefulWidget {
  const P2EntryStagger({super.key, required this.index, required this.child});
  final int index;
  final Widget child;
  @override
  State<P2EntryStagger> createState() => _P2EntryStaggerState();
}

class _P2EntryStaggerState extends State<P2EntryStagger>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 460 + 45 * widget.index.clamp(0, 8)),
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Interval(
      (45 * widget.index.clamp(0, 8)) / (460 + 45 * widget.index.clamp(0, 8)),
      1,
      curve: P2Motion.emphasized,
    ),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else if (!_c.isAnimating && _c.value == 0) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _t,
    child: widget.child,
    builder: (context, child) => Opacity(
      opacity: _t.value.clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(0, 14 * (1 - _t.value)),
        child: child,
      ),
    ),
  );
}

/// M3 "fade through": the outgoing child fades out over the first 35 %, the
/// incoming one fades in and grows from 92 % over the rest. For use as an
/// AnimatedSwitcher transitionBuilder (incoming runs forward, outgoing runs
/// in reverse, so one curve split serves both).
Widget p2FadeThrough(Widget child, Animation<double> animation) {
  final fadeIn = CurvedAnimation(
    parent: animation,
    curve: const Interval(.35, 1, curve: Cubic(0.2, 0, 0, 1)),
    reverseCurve: const Interval(.65, 1, curve: Curves.easeIn),
  );
  return FadeTransition(
    opacity: fadeIn,
    child: ScaleTransition(
      scale: Tween(begin: .94, end: 1.0).animate(fadeIn),
      alignment: Alignment.topCenter,
      child: child,
    ),
  );
}

class _RouteSnapshot extends StatefulWidget {
  const _RouteSnapshot({required this.enabled, required this.child});
  final bool enabled;
  final Widget child;
  @override
  State<_RouteSnapshot> createState() => _RouteSnapshotState();
}

class _RouteSnapshotState extends State<_RouteSnapshot> {
  late final _controller = SnapshotController(
    allowSnapshotting: widget.enabled,
  );
  @override
  void didUpdateWidget(_RouteSnapshot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.allowSnapshotting != widget.enabled) {
      _controller.allowSnapshotting = widget.enabled;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
    controller: _controller,
    mode: SnapshotMode.permissive,
    autoresize: true,
    // R12f: the child is NOT rewrapped when capture starts/stops. Flipping a
    // TickerMode + P2RouteMoving here rebuilt the whole page on the first
    // and last frame of every transition (probe: 188 + 136 rebuilds on the
    // first frames, 1037 on the last - the hitch at the end of a pop).
    // Pages are idle when they move; anything still animating just
    // refreshes the capture.
    child: widget.child,
  );
}
