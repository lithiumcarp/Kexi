import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';

import 'p2_effects.dart';
import 'p2_liquid_glass.dart';
import 'p2_palette.dart';

class P2Notice {
  const P2Notice({
    required this.key,
    required this.icon,
    required this.title,
    required this.description,
    this.lifetime,
    this.onOpen,
    this.onShown,
    this.onDismiss,
    this.actions = const [],
    this.error = false,
  });

  final Key key;
  final IconData icon;
  final String title, description;
  final Duration? lifetime;
  final VoidCallback? onOpen, onShown, onDismiss;
  final List<({String label, VoidCallback run, bool primary})> actions;
  final bool error;
}

/// One movable, non-modal banner. Its lightweight surface never samples
/// the moving composition; settled banners inherit the app's material.
class P2TopBanner extends StatefulWidget {
  const P2TopBanner({
    super.key,
    required this.notice,
    required this.onClosed,
    this.retiring = false,
  });
  final P2Notice notice;
  final VoidCallback onClosed;
  final bool retiring;

  @override
  State<P2TopBanner> createState() => _P2TopBannerState();
}

class _P2TopBannerState extends State<P2TopBanner>
    with SingleTickerProviderStateMixin {
  static const _enter = Cubic(.22, .76, .28, 1);
  static const _exit = Cubic(.46, .07, .72, .65);
  static const _travel = 24.0;
  late final _motion = AnimationController(vsync: this);
  final _pointers = <int>{};
  bool _started = false, _closing = false, _dragging = false;
  bool _accessibilityFocused = false;
  double _fromY = -_travel, _toY = 0, _fromAlpha = 0, _toAlpha = 1;
  Curve _curve = _enter;
  double _dragY = 0, _dragDistance = 0;
  Timer? _timer;
  final _timerClock = Stopwatch();
  Duration? _remaining;

  bool get _held => _pointers.isNotEmpty || _dragging || _accessibilityFocused;
  double get _y => _dragging
      ? _dragY
      : _fromY + (_toY - _fromY) * _curve.transform(_motion.value);
  double get _alpha {
    if (_dragging) return (1 + _dragY / 135).clamp(.55, 1.0);
    final t = _toAlpha == 0
        ? Curves.easeIn.transform(((_motion.value - .28) / .72).clamp(0.0, 1.0))
        : Curves.easeOut.transform((_motion.value * 1.8).clamp(0.0, 1.0));
    return _fromAlpha + (_toAlpha - _fromAlpha) * t;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _remaining = widget.notice.lifetime;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _closing) return;
      if (widget.retiring) {
        unawaited(_close());
      } else {
        widget.notice.onShown?.call();
        unawaited(_animateIn(const Duration(milliseconds: 340)));
      }
    });
  }

  @override
  void didUpdateWidget(P2TopBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.retiring && !oldWidget.retiring && !_held) {
      unawaited(_close());
    }
  }

  Future<void> _animateIn(Duration duration) async {
    try {
      await _moveTo(0, 1, _enter, duration).orCancel;
      if (mounted && !_closing) _resumeTimer();
    } on TickerCanceled {
      // An active drag or another exit owns the track.
    }
  }

  TickerFuture _moveTo(double y, double alpha, Curve curve, Duration duration) {
    final startY = _y, startAlpha = _alpha;
    _dragging = false;
    _fromY = startY;
    _fromAlpha = startAlpha;
    _toY = y;
    _toAlpha = alpha;
    _curve = curve;
    return _motion.animateFromZero(
      MediaQuery.disableAnimationsOf(context)
          ? const Duration(milliseconds: 110)
          : duration,
    );
  }

  void _resumeTimer() {
    if (_closing || _held || _motion.isAnimating) return;
    if (widget.retiring) {
      unawaited(_close());
      return;
    }
    final remaining = _remaining;
    if (remaining == null || _timer?.isActive == true) return;
    _timerClock
      ..reset()
      ..start();
    _timer = Timer(remaining, () => unawaited(_close(user: true)));
  }

  void _pauseTimer() {
    if (_timer?.isActive != true) return;
    _timer!.cancel();
    _timerClock.stop();
    _remaining = _remaining! - _timerClock.elapsed;
  }

  Future<void> _close({bool user = false, double velocity = 0}) async {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    final target = math.min(-_travel, _y - 14);
    final duration = velocity < -420
        ? const Duration(milliseconds: 175)
        : const Duration(milliseconds: 250);
    try {
      await _moveTo(target, 0, _exit, duration).orCancel;
      if (!mounted) return;
      if (user) widget.notice.onDismiss?.call();
      widget.onClosed();
    } on TickerCanceled {
      // Leaving the app discards the presentation.
    }
  }

  void _action(VoidCallback action) {
    if (_closing) return;
    unawaited(_close());
    action();
  }

  void _release(int pointer) {
    _pointers.remove(pointer);
    scheduleMicrotask(() {
      if (mounted) _resumeTimer();
    });
  }

  void _dragStart(DragStartDetails _) {
    if (_closing || !_started) return;
    _pauseTimer();
    final start = _y;
    _motion.stop(canceled: true);
    setState(() {
      _dragY = start;
      _dragDistance = 0;
      _dragging = true;
    });
  }

  void _dragUpdate(DragUpdateDetails details) {
    if (!_dragging || _closing) return;
    setState(() {
      _dragDistance += details.delta.dy;
      _dragY = (_dragY + details.delta.dy).clamp(-72.0, 0.0);
    });
  }

  void _dragEnd(DragEndDetails details) {
    if (!_dragging || _closing) return;
    final velocity = details.primaryVelocity ?? 0;
    if (_dragDistance <= -32 || (velocity <= -500 && _dragDistance < -4)) {
      unawaited(_close(user: true, velocity: velocity));
    } else {
      unawaited(_animateIn(const Duration(milliseconds: 220)));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notice = widget.notice;
    final palette = P2Palette.of(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final accent = notice.error
        ? Theme.of(context).colorScheme.error
        : palette.primary;
    final insets = MediaQuery.paddingOf(context);
    final open = notice.onOpen;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        12 + insets.left,
        insets.top,
        12 + insets.right,
        0,
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ClipRect(
            child: Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 12),
              child: AnimatedBuilder(
                animation: _motion,
                child: Semantics(
                  liveRegion: true,
                  container: true,
                  onDismiss: () => unawaited(_close(user: true)),
                  onDidGainAccessibilityFocus: () {
                    _accessibilityFocused = true;
                    _pauseTimer();
                  },
                  onDidLoseAccessibilityFocus: () {
                    _accessibilityFocused = false;
                    _resumeTimer();
                  },
                  child: Listener(
                    onPointerDown: (e) {
                      _pointers.add(e.pointer);
                      _pauseTimer();
                    },
                    onPointerUp: (e) => _release(e.pointer),
                    onPointerCancel: (e) => _release(e.pointer),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      dragStartBehavior: DragStartBehavior.down,
                      onVerticalDragStart: _dragStart,
                      onVerticalDragUpdate: _dragUpdate,
                      onVerticalDragEnd: _dragEnd,
                      onVerticalDragCancel: () {
                        if (_dragging) {
                          unawaited(
                            _animateIn(const Duration(milliseconds: 220)),
                          );
                        }
                      },
                      child: Material(
                        type: MaterialType.transparency,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            InkWell(
                              onTap: open == null ? null : () => _action(open),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: P2TopNoticeContent(
                                  icon: notice.icon,
                                  accent: accent,
                                  title: notice.title,
                                  description: notice.description,
                                  maxDescriptionLines: 2,
                                ),
                              ),
                            ),
                            if (notice.actions.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  8,
                                ),
                                child: Wrap(
                                  alignment: WrapAlignment.end,
                                  spacing: 8,
                                  children: [
                                    for (final action in notice.actions)
                                      if (action.primary)
                                        FilledButton.tonal(
                                          onPressed: () => _action(action.run),
                                          child: Text(action.label),
                                        )
                                      else
                                        TextButton(
                                          onPressed: () => _action(action.run),
                                          child: Text(action.label),
                                        ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                builder: (context, child) {
                  final moving =
                      _motion.isAnimating || _dragging || _alpha < .999;
                  return IgnorePointer(
                    ignoring: _closing || _alpha < .1,
                    child: Transform.translate(
                      offset: Offset(0, reduced ? 0 : _y),
                      child: Opacity(
                        opacity: _alpha.clamp(0.0, 1.0),
                        child: P2BackdropIsolation(
                          active: moving,
                          child: P2LiquidGlass(
                            key: notice.key,
                            radius: 26,
                            sigma: 16,
                            interactive: false,
                            opaqueColor: palette.surface,
                            child: child!,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

extension on AnimationController {
  TickerFuture animateFromZero(Duration duration) {
    value = 0;
    return animateTo(1, duration: duration);
  }
}

/// Text and icon shared by notifications shown at the top of the app.
class P2TopNoticeContent extends StatelessWidget {
  const P2TopNoticeContent({
    super.key,
    required this.icon,
    required this.accent,
    required this.title,
    required this.description,
    this.maxDescriptionLines,
  });

  final IconData icon;
  final Color accent;
  final String title, description;
  final int? maxDescriptionLines;

  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: accent, size: 23),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                maxLines: maxDescriptionLines,
                overflow: maxDescriptionLines == null
                    ? null
                    : TextOverflow.ellipsis,
                style: TextStyle(color: palette.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
