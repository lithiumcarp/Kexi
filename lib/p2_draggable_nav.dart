import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';

import 'p2_effects.dart';
import 'p2_nav_optics.dart';
import 'p2_palette.dart';

/// Geometry-only enlargement: labels and hit targets retain their native size.
/// Press/release tuning adapted from Quota Glass DockSpring (MIT).
class P2DraggableNav extends StatefulWidget {
  const P2DraggableNav({
    super.key,
    required this.selected,
    required this.onSelect,
    this.pageProgress,
  });
  final int selected;
  final ValueChanged<int> onSelect;
  final ValueListenable<double>? pageProgress;
  @override
  State<P2DraggableNav> createState() => _DraggableNavState();
}

class _DraggableNavState extends State<P2DraggableNav>
    with TickerProviderStateMixin {
  late final _position = AnimationController.unbounded(
    vsync: this,
    value: widget.selected.toDouble(),
  );
  late final _press = AnimationController.unbounded(vsync: this);
  late final _stretch = AnimationController.unbounded(vsync: this);
  static Future<ui.FragmentProgram>? _program;
  ui.FragmentShader? _backgroundShader, _tabsShader;
  final _guard = P2NavLensGuard();
  final _glyphs = P2NavGlyphCache();
  bool _loading = false, _eligible = false, _dragging = false, _active = true;
  double _tabWidth = 1, _start = 0, _distance = 0;
  int _target = 0;
  bool _navDriven = false;
  bool get _ownsPosition => _dragging || (_navDriven && _position.isAnimating);
  double get _visualPosition => !_ownsPosition && widget.pageProgress != null
      ? widget.pageProgress!.value
      : _position.value;
  bool get _reduced => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    _target = widget.selected;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _active = TickerMode.valuesOf(context).enabled;
    if (_reduced || !_active) {
      _eligible = _dragging = false;
      _position.value = widget.selected.toDouble();
      _press.value = _stretch.value = 0;
    }
    if (P2EffectsScope.liquidEnabledOf(context) &&
        ui.ImageFilter.isShaderFilterSupported &&
        !_loading &&
        _backgroundShader == null) {
      _load();
    }
  }

  Future<void> _load() async {
    _loading = true;
    try {
      final program = await (_program ??= ui.FragmentProgram.fromAsset(
        'shaders/nav_lens.frag',
      ));
      if (!mounted) return;
      setState(() {
        _backgroundShader = program.fragmentShader();
        _tabsShader = program.fragmentShader();
      });
      debugPrint('NavLens: split background / clear foreground ready');
    } catch (error) {
      debugPrint('NavLens: compatible fallback ($error)');
    }
  }

  @override
  void didUpdateWidget(P2DraggableNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pageProgress != null && oldWidget.selected != widget.selected) {
      _navDriven = false;
      _position.stop();
      _target = widget.selected;
      _position.value = widget.selected.toDouble();
      return;
    }
    if (oldWidget.selected != widget.selected &&
        !_dragging &&
        _target != widget.selected) {
      _snap(widget.selected);
    }
  }

  void _pressTo(bool down) {
    if (_reduced || !_active || !P2EffectsScope.liquidEnabledOf(context)) {
      _press.value = 0;
      return;
    }
    final velocity = _press.velocity;
    _press.animateWith(
      SpringSimulation(
        SpringDescription.withDampingRatio(
          mass: 1,
          stiffness: down ? 900 : 380,
          ratio: down ? 1 : .58,
        ),
        _press.value,
        down ? 1 : 0,
        velocity,
        tolerance: const Tolerance(distance: .0005, velocity: .005),
      ),
    );
  }

  void _stretchTo(double value) {
    if (_reduced || !_active || !P2EffectsScope.liquidEnabledOf(context)) {
      _stretch.value = 0;
      return;
    }
    _stretch.animateWith(
      SpringSimulation(
        SpringDescription.withDampingRatio(mass: 1, stiffness: 420, ratio: .72),
        _stretch.value,
        value,
        _stretch.velocity,
        tolerance: const Tolerance(distance: .0005, velocity: .005),
      ),
    );
  }

  void _snap(int target, [double velocity = 0]) {
    _target = target;
    _eligible = _dragging = false;
    _pressTo(false);
    _stretchTo(0);
    if (_reduced || !_active) {
      _position.value = target.toDouble();
      return;
    }
    _position.animateWith(
      SpringSimulation(
        SpringDescription.withDampingRatio(mass: 1, stiffness: 440, ratio: .78),
        _position.value,
        target.toDouble(),
        velocity.clamp(-6.0, 6.0),
        tolerance: const Tolerance(distance: .0005, velocity: .005),
      ),
    );
  }

  void _down(DragDownDetails details) {
    final centre = 5 + (_visualPosition.clamp(0.0, 2.0) + .5) * _tabWidth;
    _eligible =
        _active && (details.localPosition.dx - centre).abs() <= _tabWidth * .5;
    if (_eligible) _pressTo(true);
  }

  void _startDrag(DragStartDetails details) {
    if (!_eligible) return;
    final start = _visualPosition;
    _position.stop();
    _dragging = true;
    _position.value = start;
    _start = _position.value;
    _distance = 0;
  }

  void _move(DragUpdateDetails details) {
    if (!_dragging) return;
    _distance += details.delta.dx;
    final raw = _start + _distance / _tabWidth;
    _position.value = raw < 0
        ? -.07 * (1 - math.exp(raw * 3))
        : raw > 2
        ? 2 + .07 * (1 - math.exp((2 - raw) * 3))
        : raw;
    _stretchTo((details.delta.dx.abs() / _tabWidth * .55).clamp(0.0, .075));
  }

  void _end(DragEndDetails details) {
    if (!_dragging) {
      _pressTo(false);
      return;
    }
    final target = _position.value.round().clamp(0, 2);
    _navDriven = target != widget.selected;
    _snap(target, details.velocity.pixelsPerSecond.dx / _tabWidth);
    if (target != widget.selected) widget.onSelect(target);
  }

  void _cancel() {
    if (_eligible || _dragging) _snap(widget.selected);
  }

  @override
  void dispose() {
    _position.dispose();
    _press.dispose();
    _stretch.dispose();
    _backgroundShader?.dispose();
    _tabsShader?.dispose();
    _glyphs.dispose();
    super.dispose();
  }

  Widget _tabs(BuildContext context, {required bool functional}) {
    final primary = P2Palette.of(context).primary;
    return Row(
      children: [
        for (final (index, icon, label) in [
          (0, Icons.home_outlined, '首页'),
          (1, Icons.calendar_month_outlined, '课表'),
          (2, Icons.person_outline_rounded, '我的'),
        ])
          Expanded(
            child: functional
                ? Semantics(
                    selected: widget.selected == index,
                    button: true,
                    child: InkWell(
                      key: Key('p2-nav-$index'),
                      borderRadius: BorderRadius.circular(30),
                      splashFactory: NoSplash.splashFactory,
                      highlightColor: Colors.transparent,
                      onTap: () => widget.onSelect(index),
                      child: _tab(icon, label, index, primary, context),
                    ),
                  )
                : _tab(icon, label, index, primary, context),
          ),
      ],
    );
  }

  Widget _tab(
    IconData icon,
    String label,
    int index,
    Color primary,
    BuildContext context,
  ) {
    final weight = widget.pageProgress == null || _ownsPosition
        ? (widget.selected == index ? 1.0 : 0.0)
        : (1 - (_visualPosition - index).abs()).clamp(0.0, 1.0);
    final color = Color.lerp(
      Theme.of(context).colorScheme.onSurfaceVariant,
      primary,
      weight,
    )!;
    return SizedBox(
      height: 54,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 21, color: color),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final liquid = P2EffectsScope.liquidEnabledOf(context);
    final optical = P2EffectsScope.liquidMaterialOf(context);
    final level = ((optical.refraction - 5) / 6).clamp(0.0, 1.0);
    return SizedBox(
      height: 64,
      child: Material(
        type: MaterialType.transparency,
        child: P2NavPaintGuard(
          guard: _guard,
          child: LayoutBuilder(
            builder: (context, constraints) {
              _tabWidth = (constraints.maxWidth - 10) / 3;
              return Listener(
                onPointerCancel: (_) => _cancel(),
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  dragStartBehavior: DragStartBehavior.down,
                  onHorizontalDragDown: _down,
                  onHorizontalDragStart: _startDrag,
                  onHorizontalDragUpdate: _move,
                  onHorizontalDragEnd: _end,
                  onHorizontalDragCancel: _cancel,
                  child: AnimatedBuilder(
                    animation: Listenable.merge([
                      _position,
                      _press,
                      _stretch,
                      if (widget.pageProgress != null) widget.pageProgress!,
                    ]),
                    builder: (context, child) {
                      final pressure = liquid && !_reduced
                          ? _press.value.clamp(0.0, 1.0)
                          : 0.0;
                      final expansion = liquid && !_reduced
                          ? _press.value.clamp(-.18, 1.12)
                          : 0.0;
                      final velocityStretch = liquid && !_reduced
                          ? _stretch.value.clamp(-.02, .09)
                          : 0.0;
                      final scale = 1 + (78 / 56 - 1) * expansion;
                      final width =
                          (_tabWidth - 4) * scale * (1 + velocityStretch);
                      final height = 50 * scale / (1 + velocityStretch * .3);
                      // Keep the expanded lens within the screen's inset;
                      // the plate itself and its hit targets never move.
                      final centre = (5 + (_visualPosition + .5) * _tabWidth)
                          .clamp(
                            width / 2 - 8,
                            constraints.maxWidth - width / 2 + 8,
                          );
                      final lens = Rect.fromCenter(
                        center: Offset(centre, 32),
                        width: width,
                        height: height,
                      );
                      return P2NavOpticalLayers(
                        lens: lens,
                        plate: Size(constraints.maxWidth, 64),
                        pressure: pressure,
                        level: level,
                        liquid: liquid,
                        reduced: _reduced,
                        guard: _guard,
                        backgroundShader: _backgroundShader,
                        tabsShader: _tabsShader,
                        tabs: _tabs(context, functional: true),
                        glyphs: _glyphs,
                        selected: widget.selected,
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
