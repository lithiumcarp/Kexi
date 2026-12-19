// R12 动态图标：零依赖，CustomPainter + 组合 Icon。
//
// 约定（与 motion_research.md / motion_libs_research.md 对齐）：
// - 所有组件读取 MediaQuery.disableAnimations：为 true 时不启动 Ticker，直接画终态。
// - 外部触发统一用 `play` / `active` 布尔参数：false→true 的边沿触发动画，
//   true→false 走反向（或静止）。
// - 位移/缩放/形变用弹簧（可被打断、保留速度），描边/透明度用短曲线。
// - 循环动画（呼吸点、星光）只在 active 时运行，TickerMode 关闭时自动静音。
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// 是否应关闭动画（系统「移除动画」或测试里注入的 MediaQuery）。
bool _reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

Color _resolveColor(BuildContext context, Color? color) =>
    color ?? IconTheme.of(context).color ?? const Color(0xFF1F1F1F);

/// Emil「strong ease-out」，用于描边/淡入这类 effects。
const Cubic _kStrongEaseOut = Cubic(0.23, 1, 0.32, 1);

SpringDescription _spring(double ratio, double stiffness) =>
    SpringDescription.withDampingRatio(
      mass: 1,
      stiffness: stiffness,
      ratio: ratio,
    );

/// 用弹簧把 unbounded controller 推到 [target]，沿用当前速度（可打断）。
void _springTo(
  AnimationController controller,
  double target,
  SpringDescription spring,
) {
  controller.animateWith(
    SpringSimulation(spring, controller.value, target, controller.velocity),
  );
}

// ---------------------------------------------------------------------------
// 勾号路径（R12AnimatedCheck 与 R12StepBadge 共用）
// ---------------------------------------------------------------------------

Path _checkPath(Size size, {double inset = 0}) {
  final w = size.width - inset * 2;
  final h = size.height - inset * 2;
  return Path()
    ..moveTo(inset + w * 0.20, inset + h * 0.53)
    ..lineTo(inset + w * 0.42, inset + h * 0.74)
    ..lineTo(inset + w * 0.80, inset + h * 0.30);
}

void _paintPartialPath(
  Canvas canvas,
  Path path,
  double progress,
  Paint paint,
) {
  if (progress <= 0) return;
  if (progress >= 1) {
    canvas.drawPath(path, paint);
    return;
  }
  final metrics = path.computeMetrics().toList();
  final total = metrics.fold<double>(0, (sum, m) => sum + m.length);
  var remaining = total * progress;
  for (final metric in metrics) {
    if (remaining <= 0) break;
    final take = math.min(remaining, metric.length);
    canvas.drawPath(metric.extractPath(0, take), paint);
    remaining -= take;
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter({
    required this.progress,
    required this.color,
    required this.strokeWidth,
    this.inset = 0,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final double strokeWidth;
  final double inset;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    _paintPartialPath(
      canvas,
      _checkPath(size, inset: inset),
      progress.value.clamp(0.0, 1.0),
      paint,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.color != color ||
      old.strokeWidth != strokeWidth ||
      old.inset != inset ||
      old.progress != progress;
}

// ---------------------------------------------------------------------------
// 1. R12AnimatedCheck：勾号描边
// ---------------------------------------------------------------------------

/// 勾号描边动画。[play] 从 false 变 true 时从头描一遍；变回 false 时快速收回。
class R12AnimatedCheck extends StatefulWidget {
  const R12AnimatedCheck({
    super.key,
    this.play = true,
    this.size = 24,
    this.color,
    this.strokeWidth,
    this.duration = const Duration(milliseconds: 320),
    this.semanticLabel,
  });

  /// true 显示勾号（首次构建为 true 时也会播放一次描边）。
  final bool play;
  final double size;

  /// 默认取 IconTheme 颜色。
  final Color? color;

  /// 默认 size × 0.1。
  final double? strokeWidth;
  final Duration duration;
  final String? semanticLabel;

  @override
  State<R12AnimatedCheck> createState() => _R12AnimatedCheckState();
}

class _R12AnimatedCheckState extends State<R12AnimatedCheck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    reverseDuration: widget.duration * 0.5,
  );
  late final Animation<double> _progress = CurvedAnimation(
    parent: _controller,
    curve: _kStrongEaseOut,
    reverseCurve: Curves.easeIn,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _sync(initial: true);
    } else if (_reduceMotion(context)) {
      _controller.value = widget.play ? 1 : 0;
    }
  }

  @override
  void didUpdateWidget(R12AnimatedCheck old) {
    super.didUpdateWidget(old);
    _controller.duration = widget.duration;
    _controller.reverseDuration = widget.duration * 0.5;
    if (old.play != widget.play) _sync();
  }

  void _sync({bool initial = false}) {
    if (_reduceMotion(context)) {
      _controller.value = widget.play ? 1 : 0;
      return;
    }
    if (widget.play) {
      if (initial) _controller.value = 0;
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    return Semantics(
      label: widget.semanticLabel,
      checked: widget.play,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _CheckPainter(
            progress: _progress,
            color: _resolveColor(context, widget.color),
            strokeWidth: widget.strokeWidth ?? size * 0.1,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 2. R12PulseDot：呼吸点
// ---------------------------------------------------------------------------

/// 呼吸点：实心点轻微缩放 + 外圈光晕扩散淡出。[active] 为 false 或关闭动画时
/// 只显示静止的实心点。
class R12PulseDot extends StatefulWidget {
  const R12PulseDot({
    super.key,
    this.active = true,
    this.size = 12,
    this.color,
    this.period = const Duration(milliseconds: 1800),
    this.semanticLabel,
  });

  final bool active;

  /// 整个组件（含光晕）的边长；实心点直径约 size × 0.5。
  final double size;
  final Color? color;

  /// 一个呼吸周期。默认 1.8 s（≈0.55 Hz，避开 HIG 提醒的 0.2 Hz 持续振荡）。
  final Duration period;
  final String? semanticLabel;

  @override
  State<R12PulseDot> createState() => _R12PulseDotState();
}

class _R12PulseDotState extends State<R12PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(R12PulseDot old) {
    super.didUpdateWidget(old);
    if (old.period != widget.period) _controller.duration = widget.period;
    if (old.active != widget.active || old.period != widget.period) _sync();
  }

  void _sync() {
    if (widget.active && !_reduceMotion(context)) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final animating = widget.active && !_reduceMotion(context);
    return Semantics(
      label: widget.semanticLabel,
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(
          painter: _PulsePainter(
            t: _controller,
            color: _resolveColor(context, widget.color),
            animating: animating,
          ),
        ),
      ),
    );
  }
}

class _PulsePainter extends CustomPainter {
  _PulsePainter({
    required this.t,
    required this.color,
    required this.animating,
  }) : super(repaint: t);

  final Animation<double> t;
  final Color color;
  final bool animating;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final maxR = size.shortestSide / 2;
    final dotR = maxR * 0.5;
    if (!animating) {
      canvas.drawCircle(center, dotR, Paint()..color = color);
      return;
    }
    final v = t.value;
    // 光晕：从点的边缘扩散到外框，同时淡出（ease-out）。
    final halo = Curves.easeOut.transform(v);
    final haloR = dotR + (maxR - dotR) * halo;
    canvas.drawCircle(
      center,
      haloR,
      Paint()..color = color.withValues(alpha: color.a * 0.35 * (1 - halo)),
    );
    // 实心点：0.88 ↔ 1.0 的正弦呼吸。
    final breath = 0.94 + 0.06 * math.cos(v * 2 * math.pi);
    canvas.drawCircle(center, dotR * breath, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PulsePainter old) =>
      old.color != color || old.animating != animating || old.t != t;
}

// ---------------------------------------------------------------------------
// 3. R12BellRing：铃铛摆动
// ---------------------------------------------------------------------------

/// 铃铛。[active] 从 false 变 true 时以顶部为轴阻尼摆动一次（≈0.8 s），
/// 之后静止为「已开启」图标；false 时为空心铃铛。
class R12BellRing extends StatefulWidget {
  const R12BellRing({
    super.key,
    this.active = false,
    this.size = 24,
    this.color,
    this.maxAngle = 0.32,
    this.duration = const Duration(milliseconds: 820),
    this.semanticLabel,
  });

  final bool active;
  final double size;
  final Color? color;

  /// 最大摆角（弧度），默认约 18°。
  final double maxAngle;
  final Duration duration;
  final String? semanticLabel;

  @override
  State<R12BellRing> createState() => _R12BellRingState();
}

class _R12BellRingState extends State<R12BellRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduceMotion(context)) _controller.value = 1;
  }

  @override
  void didUpdateWidget(R12BellRing old) {
    super.didUpdateWidget(old);
    _controller.duration = widget.duration;
    if (!old.active && widget.active && !_reduceMotion(context)) {
      _controller.forward(from: 0);
    } else if (!widget.active) {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 阻尼正弦：振幅按 e^(-3.2t)·(1-t) 衰减，t=1 时严格回到 0。
  double _angle(double t) {
    if (t <= 0 || t >= 1) return 0;
    final envelope = math.exp(-3.2 * t) * (1 - t);
    return widget.maxAngle * envelope * math.sin(t * 2 * math.pi * 3);
  }

  @override
  Widget build(BuildContext context) {
    final color = _resolveColor(context, widget.color);
    final icon = Icon(
      widget.active
          ? Icons.notifications_active_rounded
          : Icons.notifications_none_rounded,
      size: widget.size,
      color: color,
      semanticLabel: widget.semanticLabel,
    );
    return SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        child: icon,
        builder: (context, child) => Transform.rotate(
          angle: _angle(_controller.value),
          alignment: const Alignment(0, -0.82),
          child: child,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 4. R12SparkleIcon：AI 星光闪烁
// ---------------------------------------------------------------------------

/// AI 星光：一颗主四角星缓慢「呼吸」，两颗小星错相闪烁。
/// [active] 为 false 或关闭动画时显示静止的完整星光。
class R12SparkleIcon extends StatefulWidget {
  const R12SparkleIcon({
    super.key,
    this.active = true,
    this.size = 24,
    this.color,
    this.accentColor,
    this.period = const Duration(milliseconds: 2600),
    this.semanticLabel,
  });

  final bool active;
  final double size;

  /// 主星颜色，默认取 IconTheme。
  final Color? color;

  /// 小星颜色，默认与主星相同。
  final Color? accentColor;
  final Duration period;
  final String? semanticLabel;

  @override
  State<R12SparkleIcon> createState() => _R12SparkleIconState();
}

class _R12SparkleIconState extends State<R12SparkleIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(R12SparkleIcon old) {
    super.didUpdateWidget(old);
    if (old.period != widget.period) _controller.duration = widget.period;
    if (old.active != widget.active || old.period != widget.period) _sync();
  }

  void _sync() {
    if (widget.active && !_reduceMotion(context)) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = _resolveColor(context, widget.color);
    return Semantics(
      label: widget.semanticLabel,
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(
          painter: _SparklePainter(
            t: _controller,
            color: color,
            accent: widget.accentColor ?? color,
            animating: widget.active && !_reduceMotion(context),
          ),
        ),
      ),
    );
  }
}

class _SparklePainter extends CustomPainter {
  _SparklePainter({
    required this.t,
    required this.color,
    required this.accent,
    required this.animating,
  }) : super(repaint: t);

  final Animation<double> t;
  final Color color;
  final Color accent;
  final bool animating;

  /// 四角星：四个尖端 + 向内收的二次贝塞尔腰身。
  static Path _star(Offset c, double r) {
    final waist = r * 0.18;
    return Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx + waist, c.dy - waist, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx + waist, c.dy + waist, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx - waist, c.dy + waist, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx - waist, c.dy - waist, c.dx, c.dy - r)
      ..close();
  }

  /// 0→1→0 的平滑闪烁，[phase] 错开相位，[duty] 控制亮起占比。
  static double _twinkle(double v, double phase, double duty) {
    final x = (v + phase) % 1.0;
    if (x > duty) return 0;
    return math.sin(x / duty * math.pi);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final main = Offset(s * 0.42, s * 0.56);
    final small1 = Offset(s * 0.80, s * 0.22);
    final small2 = Offset(s * 0.82, s * 0.80);

    double mainScale = 1, mainAngle = 0, k1 = 1, k2 = 1;
    if (animating) {
      final v = t.value;
      mainScale = 0.92 + 0.08 * (0.5 - 0.5 * math.cos(v * 2 * math.pi));
      mainAngle = 0.08 * math.sin(v * 2 * math.pi);
      k1 = _twinkle(v, 0.0, 0.45);
      k2 = _twinkle(v, 0.5, 0.45);
    }

    canvas.save();
    canvas.translate(main.dx, main.dy);
    canvas.rotate(mainAngle);
    canvas.drawPath(
      _star(Offset.zero, s * 0.36 * mainScale),
      Paint()..color = color,
    );
    canvas.restore();

    void small(Offset c, double k, double r) {
      if (k <= 0.001) return;
      canvas.drawPath(
        _star(c, r * (0.55 + 0.45 * k)),
        Paint()..color = accent.withValues(alpha: accent.a * k),
      );
    }

    small(small1, k1, s * 0.15);
    small(small2, k2, s * 0.10);
  }

  @override
  bool shouldRepaint(_SparklePainter old) =>
      old.color != color ||
      old.accent != accent ||
      old.animating != animating ||
      old.t != t;
}

// ---------------------------------------------------------------------------
// 5. R12ThemeToggleIcon：太阳 ↔ 月亮形变
// ---------------------------------------------------------------------------

/// 太阳与月亮之间的形变。[active] 为 true 显示月亮（深色），false 显示太阳。
/// 形变由弹簧驱动：光芒收拢旋转、圆盘放大、「咬口」从右上滑入。
class R12ThemeToggleIcon extends StatefulWidget {
  const R12ThemeToggleIcon({
    super.key,
    this.active = false,
    this.size = 24,
    this.color,
    this.semanticLabel,
  });

  /// true = 月亮（深色模式），false = 太阳（浅色模式）。
  final bool active;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  State<R12ThemeToggleIcon> createState() => _R12ThemeToggleIconState();
}

class _R12ThemeToggleIconState extends State<R12ThemeToggleIcon>
    with SingleTickerProviderStateMixin {
  // ζ0.72 / k260：≈4% 过冲，形变末端有一点「落定」感，约 450 ms 收敛。
  static final SpringDescription _kSpring = _spring(0.72, 260);

  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
    value: widget.active ? 1 : 0,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduceMotion(context)) {
      _controller.value = widget.active ? 1 : 0;
    }
  }

  @override
  void didUpdateWidget(R12ThemeToggleIcon old) {
    super.didUpdateWidget(old);
    if (old.active == widget.active) return;
    final target = widget.active ? 1.0 : 0.0;
    if (_reduceMotion(context)) {
      _controller.value = target;
    } else {
      _springTo(_controller, target, _kSpring);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.semanticLabel ?? (widget.active ? '深色模式' : '浅色模式'),
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(
          painter: _SunMoonPainter(
            t: _controller,
            color: _resolveColor(context, widget.color),
          ),
        ),
      ),
    );
  }
}

class _SunMoonPainter extends CustomPainter {
  _SunMoonPainter({required this.t, required this.color}) : super(repaint: t);

  final Animation<double> t;
  final Color color;

  static double _lerp(double a, double b, double x) => a + (b - a) * x;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final c = size.center(Offset.zero);
    final raw = t.value; // 可能因弹簧过冲略超出 [0, 1]
    final x = raw.clamp(0.0, 1.0);

    // 圆盘：太阳 0.21s → 月亮 0.34s（半径），过冲时允许轻微放大。
    final bodyR = s * _lerp(0.21, 0.34, raw.clamp(-0.1, 1.1));
    final body = Path()..addOval(Rect.fromCircle(center: c, radius: bodyR));

    // 咬口：从右上方圆盘外滑入。
    final biteR = s * _lerp(0.16, 0.27, x);
    final biteFar = c + Offset(s * 0.62, -s * 0.62);
    final biteNear = c + Offset(s * 0.17, -s * 0.15);
    final biteC = Offset.lerp(biteFar, biteNear, x)!;
    final bite = Path()..addOval(Rect.fromCircle(center: biteC, radius: biteR));

    final fill = Paint()..color = color;
    canvas.drawPath(Path.combine(PathOperation.difference, body, bite), fill);

    // 光芒：8 条，随形变缩短、淡出并旋转 45°。
    final rayAlpha = (1 - x * 1.6).clamp(0.0, 1.0);
    if (rayAlpha <= 0) return;
    final rayPaint = Paint()
      ..color = color.withValues(alpha: color.a * rayAlpha)
      ..strokeWidth = s * 0.075
      ..strokeCap = StrokeCap.round;
    final inner = s * 0.31;
    final len = s * 0.10 * (1 - x);
    final spin = x * math.pi / 4;
    for (var i = 0; i < 8; i++) {
      final a = spin + i * math.pi / 4;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + dir * inner, c + dir * (inner + len), rayPaint);
    }
  }

  @override
  bool shouldRepaint(_SunMoonPainter old) => old.color != color || old.t != t;
}

// ---------------------------------------------------------------------------
// 6. R12StepBadge：步骤徽章（数字 → 勾，带弹性）
// ---------------------------------------------------------------------------

/// 步骤徽章。未完成：描边圆 + 数字；完成：实心圆 + 勾。
/// [done] 切换时用欠阻尼弹簧驱动：数字先缩小淡出，圆填满并轻微弹起，勾随后描出。
class R12StepBadge extends StatefulWidget {
  const R12StepBadge({
    super.key,
    required this.step,
    this.done = false,
    this.size = 24,
    this.color,
    this.onColor,
    this.semanticLabel,
  });

  /// 显示的步骤序号（未完成时）。
  final int step;

  /// true 时变形为勾。
  final bool done;
  final double size;

  /// 主色：描边、数字、完成后的填充。默认取 IconTheme。
  final Color? color;

  /// 完成后勾的颜色，默认白色。
  final Color? onColor;
  final String? semanticLabel;

  @override
  State<R12StepBadge> createState() => _R12StepBadgeState();
}

class _R12StepBadgeState extends State<R12StepBadge>
    with SingleTickerProviderStateMixin {
  // ζ0.55 / k520：≈12% 过冲，「啪」一下落定，约 350 ms。
  static final SpringDescription _kSpring = _spring(0.55, 520);

  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
    value: widget.done ? 1 : 0,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduceMotion(context)) _controller.value = widget.done ? 1 : 0;
  }

  @override
  void didUpdateWidget(R12StepBadge old) {
    super.didUpdateWidget(old);
    if (old.done == widget.done) return;
    final target = widget.done ? 1.0 : 0.0;
    if (_reduceMotion(context)) {
      _controller.value = target;
    } else {
      _springTo(_controller, target, _kSpring);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = _resolveColor(context, widget.color);
    final onColor = widget.onColor ?? const Color(0xFFFFFFFF);
    final size = widget.size;
    return Semantics(
      label: widget.semanticLabel ??
          '第 ${widget.step} 步，${widget.done ? '已完成' : '未完成'}',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final v = _controller.value;
            final x = v.clamp(0.0, 1.0);
            // 过冲部分转成整体缩放，再叠一个中途的小鼓包。
            final scale = 1 + (v - x) * 0.9 + 0.06 * math.sin(math.pi * x);
            final numberOpacity = (1 - x * 2.5).clamp(0.0, 1.0);
            final checkProgress = ((x - 0.35) / 0.65).clamp(0.0, 1.0);
            return Transform.scale(
              scale: scale,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: _BadgeRingPainter(
                      fill: x,
                      color: color,
                      strokeWidth: size * 0.08,
                    ),
                  ),
                  Center(
                    child: Opacity(
                      opacity: numberOpacity,
                      child: Transform.scale(
                        scale: 1 - x * 0.4,
                        child: Text(
                          '${widget.step}',
                          textDirection: TextDirection.ltr,
                          maxLines: 1,
                          style: TextStyle(
                            color: color,
                            fontSize: size * 0.48,
                            height: 1,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ),
                  CustomPaint(
                    painter: _CheckPainter(
                      progress: AlwaysStoppedAnimation<double>(checkProgress),
                      color: onColor,
                      strokeWidth: size * 0.1,
                      inset: size * 0.14,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BadgeRingPainter extends CustomPainter {
  _BadgeRingPainter({
    required this.fill,
    required this.color,
    required this.strokeWidth,
  });

  /// 0 = 只有描边，1 = 实心。
  final double fill;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(
      c,
      r - strokeWidth / 2,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
    if (fill > 0) {
      // 填充从中心长出（ease-out），盖住描边内侧。
      final grow = Curves.easeOut.transform(fill);
      canvas.drawCircle(c, r * grow, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_BadgeRingPainter old) =>
      old.fill != fill || old.color != color || old.strokeWidth != strokeWidth;
}
