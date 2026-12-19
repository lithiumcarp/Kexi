import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../p2_haptics.dart';

import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';

import '../p2_liquid_glass.dart';
import '../p2_palette.dart';
import 'r11_tokens.dart';

/// Pure A/B geometry: every size and position derives from one progress
/// value (0 = A expanded, 1 = B compact). Used by the dock, the docked AI orb
/// and tests, so the two objects can never drift apart.
@immutable
class R11DockGeometry {
  factory R11DockGeometry.compute(Size screen, EdgeInsets safe, double p) {
    final t = p.clamp(0.0, 1.0);
    final h = lerpDouble(R11Tokens.dockHeightA, R11Tokens.dockHeightB, t)!;
    final orb = lerpDouble(R11Tokens.orbA, R11Tokens.orbB, t)!;
    final bottom = screen.height - safe.bottom - R11Tokens.dockBottom;
    final rightB = R11Tokens.dockSide + R11Tokens.orbB + R11Tokens.orbGap;
    final right = lerpDouble(R11Tokens.dockSide, rightB, t)!;
    final dock = Rect.fromLTRB(
      R11Tokens.dockSide + safe.left,
      bottom - h,
      screen.width - right - safe.right,
      bottom,
    );
    final centerA = Offset(
      screen.width - safe.right - R11Tokens.dockSide - R11Tokens.orbA / 2,
      dock.top - R11Tokens.orbGap - R11Tokens.orbA / 2,
    );
    final centerB = Offset(
      screen.width - safe.right - R11Tokens.dockSide - R11Tokens.orbB / 2,
      dock.center.dy,
    );
    final center = Offset.lerp(centerA, centerB, t)!;
    return R11DockGeometry._(
      t,
      dock,
      Rect.fromCenter(center: center, width: orb, height: orb),
      (1 - t * 1.7).clamp(0.0, 1.0),
    );
  }
  const R11DockGeometry._(
    this.progress,
    this.dock,
    this.orb,
    this.labelOpacity,
  );
  final double progress;
  final Rect dock;
  final Rect orb;
  final double labelOpacity;

  /// Height reserved under scrolling content so the last course is never
  /// hidden behind the dock (A state, the larger one).
  static double contentInset(EdgeInsets safe) =>
      safe.bottom +
      R11Tokens.dockBottom +
      R11Tokens.dockHeightA +
      R11Tokens.orbGap +
      R11Tokens.orbA +
      12;
}

/// Scroll-aware A/B state. Vertical content scrolling down compacts, up
/// expands; horizontal pager/week gestures and nested drags are ignored.
class R11DockScrollState extends ChangeNotifier
    implements ValueListenable<double> {
  R11DockScrollState({required TickerProvider vsync})
    : _controller = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: R11Tokens.morphMs),
      ) {
    _controller.addListener(notifyListeners);
  }
  final AnimationController _controller;
  bool reduced = false;
  @override
  double get value => _controller.value;

  /// Returns false so other listeners keep receiving the notification.
  bool handle(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n is ScrollUpdateNotification && n.dragDetails != null ||
        n is ScrollUpdateNotification && n.scrollDelta != null) {
      final delta = n.scrollDelta ?? 0;
      if (n.metrics.pixels <= n.metrics.minScrollExtent + 4) {
        settle(0);
        return false;
      }
      if (reduced) {
        if (delta.abs() > 6) settle(delta > 0 ? 1 : 0);
        return false;
      }
      // AnimationController.value notifies even when unchanged; at the A or B
      // end every scroll frame rebuilt the dock and orb. Skip no-op writes.
      final next = (_controller.value + delta / 72).clamp(0.0, 1.0);
      if (next == _controller.value && !_controller.isAnimating) return false;
      _controller.stop();
      _controller.value = next;
    } else if (n is ScrollEndNotification) {
      settle(_controller.value >= .5 ? 1 : 0);
    } else if (n is UserScrollNotification &&
        n.direction == ScrollDirection.idle) {
      settle(_controller.value >= .5 ? 1 : 0);
    }
    return false;
  }

  /// Interruptible, reversible: animates from the current value.
  void settle(double target) {
    if (reduced) {
      _controller.value = target;
      return;
    }
    if ((_controller.value - target).abs() < .001) return;
    _controller.animateTo(target, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

class R11DockItem {
  const R11DockItem(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon, selectedIcon;
}

const r11DockItems = [
  R11DockItem('日程', Icons.home_outlined, Icons.home_rounded),
  R11DockItem(
    '课表',
    Icons.calendar_month_outlined,
    Icons.calendar_month_rounded,
  ),
  R11DockItem('课表集', Icons.layers_outlined, Icons.layers_rounded),
  R11DockItem('设置', Icons.tune_rounded, Icons.tune_rounded),
];

/// Four equal cells, 26dp icons, 11dp labels. Material comes from
/// P2LiquidGlass (obeys the adaptive glass gate). The selected capsule is a
/// Kyant-style liquid drop: it follows the pager continuously, can be dragged
/// across the dock (release snaps to the nearest tab with a spring), swells
/// while pressed and squashes along its velocity.
class R11AdaptiveDock extends StatefulWidget {
  const R11AdaptiveDock({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.dock,
    this.pageProgress,
  });
  final int selected;
  final ValueChanged<int> onSelect;
  final ValueListenable<double> dock;
  final ValueListenable<double>? pageProgress;

  @override
  State<R11AdaptiveDock> createState() => _R11AdaptiveDockState();
}

class _R11AdaptiveDockState extends State<R11AdaptiveDock>
    with TickerProviderStateMixin {
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
    reverseDuration: const Duration(milliseconds: 260),
  );
  // Snap-back position after a drag (spring, interruptible).
  late final AnimationController _snap = AnimationController.unbounded(
    vsync: this,
  );
  double? _drag; // fractional index while dragging / snapping
  double _velocity = 0; // cells per second, for squash

  // R13: per-frame state lives in notifiers, not in setState. Before, one
  // AnimatedBuilder rebuilt the whole dock (glass, gesture layer, 4 cells,
  // ~82-86 elements) on every pager frame. Now the glass and the cell
  // scaffolding are built once; a frame only rebuilds the indicator and the
  // cells whose tint/lift actually changed (usually the two the page sits
  // between). Records compare by value, so a ValueNotifier skips no-ops.
  final _indicator = ValueNotifier<({double page, double press, double squash})>(
    (page: 0, press: 0, squash: 0),
  );
  final _cells = [
    for (var i = 0; i < r11DockItems.length; i++)
      ValueNotifier<({double weight, double lift})>((weight: 0, lift: 0)),
  ];

  double get _page =>
      _drag ?? widget.pageProgress?.value ?? widget.selected.toDouble();

  void _sync() {
    final page = _page;
    final press = Curves.easeOutBack.transform(_press.value.clamp(0.0, 1.0));
    _indicator.value = (
      page: page.clamp(0.0, r11DockItems.length - 1.0),
      press: _press.value,
      squash: (_velocity.abs() / 14).clamp(0.0, .18),
    );
    for (var i = 0; i < _cells.length; i++) {
      final w = (1 - (page - i).abs()).clamp(0.0, 1.0);
      _cells[i].value = (weight: w, lift: press * w);
    }
  }

  @override
  void initState() {
    super.initState();
    _press.addListener(_sync);
    widget.pageProgress?.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(R11AdaptiveDock old) {
    super.didUpdateWidget(old);
    if (old.pageProgress != widget.pageProgress) {
      old.pageProgress?.removeListener(_sync);
      widget.pageProgress?.addListener(_sync);
    }
    _sync();
  }

  @override
  void dispose() {
    widget.pageProgress?.removeListener(_sync);
    _press.dispose();
    _snap.dispose();
    _indicator.dispose();
    for (final c in _cells) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _reduced => MediaQuery.disableAnimationsOf(context);

  void _start(double page) {
    _snap.stop();
    _drag = page;
    _velocity = 0;
    if (!_reduced) _press.forward();
    _sync();
  }

  void _update(double dx, double cell) {
    if (_drag == null) return;
    final before = _drag!.round();
    _drag = (_drag! + dx / cell).clamp(0.0, r11DockItems.length - 1.0);
    _sync();
    // A tick each time the drop crosses into another tab while dragging.
    if (_drag!.round() != before) P2HapticScope.selection(context);
  }

  void _end(double velocityPx, double cell) {
    final from = _drag;
    if (from == null) return;
    final v = velocityPx / cell;
    final target = (from + v * .12).round().clamp(0, r11DockItems.length - 1);
    _press.reverse();
    if (target != widget.selected) widget.onSelect(target);
    if (_reduced) {
      _drag = null;
      _sync();
      return;
    }
    _snap.value = from;
    void tick() {
      _drag = _snap.value;
      _velocity = _snap.velocity;
      _sync();
    }

    _snap.addListener(tick);
    _snap
        .animateWith(
          SpringSimulation(
            const SpringDescription(mass: 1, stiffness: 420, damping: 30),
            from,
            target.toDouble(),
            v,
          ),
        )
        .whenCompleteOrCancel(() {
          _snap.removeListener(tick);
          if (mounted) {
            _drag = null;
            _velocity = 0;
            _sync();
          }
        });
  }

  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final media = MediaQuery.of(context);
    return LayoutBuilder(
      // Only the scroll-driven A/B morph (rare, short) rebuilds this level.
      builder: (context, constraints) => ValueListenableBuilder<double>(
        valueListenable: widget.dock,
        builder: (context, morph, _) {
          final g = R11DockGeometry.compute(
            constraints.biggest,
            media.padding,
            morph,
          );
          final cell = g.dock.width / r11DockItems.length;
          return Stack(
            children: [
              Positioned.fromRect(
                rect: g.dock,
                child: Semantics(
                  container: true,
                  label: '主导航',
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragStart: (_) => _start(_page),
                    onHorizontalDragUpdate: (d) => _update(d.delta.dx, cell),
                    onHorizontalDragEnd: (d) =>
                        _end(d.velocity.pixelsPerSecond.dx, cell),
                    onHorizontalDragCancel: () => _end(0, cell),
                    child: P2LiquidGlass(
                      key: const Key('r11-dock'),
                      radius: g.dock.height / 2,
                      sigma: 16,
                      interactive: false,
                      opaqueColor: palette.surface,
                      // R12d: the glass hands its child loose constraints,
                      // so the Stack shrank to the 48dp row and sat at the
                      // top of the 66dp dock (indicator 38dp tall, icons
                      // ~9dp high: device report "二级框没对齐、元素偏上").
                      // Force the content to the dock's exact size.
                      child: SizedBox.fromSize(
                        size: g.dock.size,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ValueListenableBuilder(
                              valueListenable: _indicator,
                              builder: (context, s, _) {
                                final press = Curves.easeOutBack.transform(
                                  s.press.clamp(0.0, 1.0),
                                );
                                return Positioned(
                                  key: const Key('p2-nav-indicator'),
                                  left: s.page * cell + 5,
                                  top: 5,
                                  bottom: 5,
                                  width: cell - 10,
                                  child: IgnorePointer(
                                    child: Transform.scale(
                                      scaleX: 1 + press * .10 + s.squash,
                                      scaleY: 1 + press * .10 - s.squash * .5,
                                      child: _DropIndicator(
                                        color: palette.navSelected,
                                        radius: (g.dock.height - 10) / 2,
                                        press: s.press,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (var i = 0; i < r11DockItems.length; i++)
                                  Expanded(
                                    child: _DockCell(
                                      index: i,
                                      item: r11DockItems[i],
                                      selected: widget.selected == i,
                                      state: _cells[i],
                                      labelOpacity: g.labelOpacity,
                                      onTap: () {
                                        if (i != widget.selected) {
                                          P2HapticScope.selection(context);
                                        }
                                        widget.onSelect(i);
                                      },
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The selected "drop": a tinted capsule with a specular top rim; while
/// pressed it brightens like a lifted lens.
class _DropIndicator extends StatelessWidget {
  const _DropIndicator({
    required this.color,
    required this.radius,
    required this.press,
  });
  final Color color;
  final double radius, press;
  @override
  Widget build(BuildContext context) {
    // R12b: one material, not glass-in-glass. The selection is a soft tint
    // of the same surface (iOS 26 tab bar style); no rim, no gradient, no
    // border. Pressing only deepens the tint and lifts it a little.
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: Color.alphaBlend(
          color.withValues(alpha: (dark ? .20 : .12) + press * .06),
          (dark ? Colors.white : Colors.black).withValues(
            alpha: dark ? .06 : .035,
          ),
        ),
      ),
    );
  }
}

class _DockCell extends StatelessWidget {
  const _DockCell({
    required this.index,
    required this.item,
    required this.selected,
    required this.state,
    required this.labelOpacity,
    required this.onTap,
  });
  final int index;
  final R11DockItem item;
  final bool selected;
  final ValueListenable<({double weight, double lift})> state;
  final double labelOpacity;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final label = labelOpacity > .01;
    final textScaler = MediaQuery.textScalerOf(
      context,
    ).clamp(maxScaleFactor: 1.3);
    // Static scaffolding (semantics, ink, layout) is built once; only the
    // tinted leaves below listen to the per-frame cell state.
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: InkWell(
        key: Key('p2-nav-$index'),
        onTap: onTap,
        customBorder: const StadiumBorder(),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              _SelectPop(
                selected: selected,
                child: ValueListenableBuilder(
                  valueListenable: state,
                  builder: (context, s, _) => Transform.scale(
                    scale: 1 + s.lift * .12,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      switchInCurve: Curves.easeOut,
                      switchOutCurve: Curves.easeIn,
                      child: Icon(
                        s.weight > .5 ? item.selectedIcon : item.icon,
                        key: ValueKey(s.weight > .5),
                        size: R11Tokens.dockIcon,
                        color: Color.lerp(
                          palette.muted,
                          palette.navSelected,
                          s.weight,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (label)
                Opacity(
                  opacity: labelOpacity,
                  child: SizedBox(
                    height: 15 * labelOpacity,
                    child: OverflowBox(
                      maxHeight: 15,
                      alignment: Alignment.topCenter,
                      child: ValueListenableBuilder(
                        valueListenable: state,
                        builder: (context, s, _) => Text(
                          item.label,
                          maxLines: 1,
                          textScaler: textScaler,
                          style: TextStyle(
                            fontSize: R11Tokens.dockLabel,
                            height: 1.3,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: Color.lerp(
                              palette.muted,
                              palette.navSelected,
                              s.weight,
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
    );
  }
}

/// R12b: a tab icon "pops" (squash then spring past 1) the moment it becomes
/// selected, like iOS 26 / ChatGPT tab bars. Reduce-motion skips it.
class _SelectPop extends StatefulWidget {
  const _SelectPop({required this.selected, required this.child});
  final bool selected;
  final Widget child;
  @override
  State<_SelectPop> createState() => _SelectPopState();
}

class _SelectPopState extends State<_SelectPop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: 1,
  );
  @override
  void didUpdateWidget(_SelectPop old) {
    super.didUpdateWidget(old);
    if (widget.selected &&
        !old.selected &&
        !MediaQuery.disableAnimationsOf(context)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static final _curve = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: .82,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 22,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: .82,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.elasticOut)),
      weight: 78,
    ),
  ]);

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _curve.animate(_c), child: widget.child);
}
