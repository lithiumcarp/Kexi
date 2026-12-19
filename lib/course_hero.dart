import 'dart:ui' show lerpDouble;
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'demo_data.dart';

const _ink = Color(0xFF233B60);
const _muted = Color(0xFF6F84A4);

/// A single visible surface is used at both ends and throughout the flight.
/// The experimental tag belongs to the tapped occurrence and source location.
class CourseHeroCard extends StatefulWidget {
  const CourseHeroCard({
    super.key,
    required this.course,
    required this.heroTag,
    required this.height,
    this.featured = false,
  });

  final DemoCourse course;
  final String heroTag;
  final double height;
  final bool featured;

  @override
  State<CourseHeroCard> createState() => _CourseHeroCardState();
}

class _CourseHeroCardState extends State<CourseHeroCard> {
  bool _opening = false;

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    await Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        opaque: false,
        transitionDuration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 420),
        reverseTransitionDuration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 400),
        pageBuilder: (context, animation, secondaryAnimation) =>
            CourseDetailPage(
              course: widget.course,
              heroTag: widget.heroTag,
              reduceMotion: reduceMotion,
              backdropAnimation: animation,
            ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            child,
      ),
    );
    _opening = false;
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.of(context).disableAnimations;
    return Semantics(
      button: true,
      label: '${widget.course.title}，查看课程详情，P0 演示数据',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _open,
        child: SizedBox(
          height: widget.height,
          child: HeroMode(
            enabled: !reduced,
            child: Hero(
              tag: widget.heroTag,
              transitionOnUserGestures: true,
              flightShuttleBuilder:
                  (
                    flightContext,
                    animation,
                    direction,
                    fromContext,
                    toContext,
                  ) {
                    return AnimatedBuilder(
                      animation: animation,
                      builder: (context, child) => CourseSurface(
                        key: const ValueKey('course-flight-surface'),
                        course: widget.course,
                        progress: animation.value.clamp(0.0, 1.0),
                        featured: widget.featured,
                      ),
                    );
                  },
              placeholderBuilder: (context, size, child) => SizedBox.fromSize(
                size: size,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: widget.course.tint,
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
              ),
              child: CourseSurface(
                course: widget.course,
                progress: 0,
                featured: widget.featured,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CourseDetailPage extends StatelessWidget {
  const CourseDetailPage({
    super.key,
    required this.course,
    required this.heroTag,
    required this.reduceMotion,
    required this.backdropAnimation,
  });

  final DemoCourse course;
  final String heroTag;
  final bool reduceMotion;
  final Animation<double> backdropAnimation;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          Positioned.fill(
            child: FadeTransition(
              opacity: backdropAnimation,
              child: ColoredBox(
                color: dark ? const Color(0xF00C1728) : const Color(0xF0EEF4FF),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: HeroMode(
                enabled: !reduceMotion,
                child: Hero(
                  tag: heroTag,
                  transitionOnUserGestures: true,
                  child: CourseSurface(
                    course: course,
                    progress: 1,
                    onClose: () => Navigator.of(context).maybePop(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CourseSurface extends StatelessWidget {
  const CourseSurface({
    super.key,
    required this.course,
    required this.progress,
    this.onClose,
    this.featured = false,
  });

  final DemoCourse course;
  final double progress;
  final VoidCallback? onClose;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark
        ? Color.lerp(course.tint, const Color(0xFF233751), 0.78)!
        : course.tint;
    final foreground = dark ? const Color(0xFFF3F7FF) : _ink;
    final secondary = dark ? const Color(0xFFB9CAE1) : _muted;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final compactDensity = ((w - 45) / 245).clamp(0.0, 1.0);
        final sourceLeft = lerpDouble(5, 20, compactDensity)!;
        final left = lerpDouble(sourceLeft, 30, p)!;
        final top = lerpDouble(lerpDouble(8, 55, compactDensity)!, 118, p)!;
        final titleSize = lerpDouble(
          lerpDouble(10.5, 21, compactDensity)!,
          32,
          p,
        )!;
        final radius = lerpDouble(16, 30, p)!;
        final metaOpacity = featured
            ? 1.0
            : ((p - 0.55) / 0.35).clamp(0.0, 1.0) *
                  ((w - 230) / 40).clamp(0.0, 1.0);
        // Wait until the flying card is wide enough before revealing detail
        // copy. Otherwise Chinese glyphs can stack vertically inside a narrow
        // weekly cell during the first half of the Hero flight.
        final detailLabelOpacity =
            ((p - 0.70) / 0.20).clamp(0.0, 1.0) *
            ((w - 230) / 40).clamp(0.0, 1.0);
        final detailExtras =
            ((p - 0.78) / 0.22).clamp(0.0, 1.0) *
            ((w - 270) / 45).clamp(0.0, 1.0);
        final titleStyle = TextStyle(
          color: foreground,
          fontSize: titleSize,
          height: 1.15,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        );
        final textWidth = math.max(1.0, w - 2 * left);
        final titlePainter = TextPainter(
          text: TextSpan(text: course.title, style: titleStyle),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 4,
          ellipsis: '…',
        )..layout(maxWidth: textWidth);
        final titleBottom = top + titlePainter.height;
        titlePainter.dispose();
        final metaTop = lerpDouble(119, math.max(207.0, titleBottom + 14), p)!;
        final metaStyle = TextStyle(
          color: secondary,
          fontSize: lerpDouble(12, 15, p),
          height: 1.25,
          fontWeight: FontWeight.w500,
        );
        final metaText = '${course.time}  ·  ${course.room}';
        final metaPainter = TextPainter(
          text: TextSpan(text: metaText, style: metaStyle),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 2,
          ellipsis: '…',
        )..layout(maxWidth: textWidth);
        final extrasTop = math.max(266.0, metaTop + metaPainter.height + 20);
        metaPainter.dispose();

        return Material(
          color: Colors.transparent,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    base,
                    Color.lerp(
                      base,
                      dark ? const Color(0xFF182A43) : Colors.white,
                      0.72,
                    )!,
                  ],
                ),
              ),
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned(
                    right: lerpDouble(-26, -48, p),
                    top: lerpDouble(-45, -42, p),
                    child: Container(
                      width: lerpDouble(110, 230, p),
                      height: lerpDouble(110, 230, p),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(
                          alpha: dark ? 0.04 : 0.26,
                        ),
                      ),
                    ),
                  ),
                  if (featured)
                    Positioned(
                      top: lerpDouble(15, 55, p),
                      left: left,
                      right: 52,
                      child: Opacity(
                        opacity: 1 - p,
                        child: Text(
                          '下一节课程  /  NEXT CLASS',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: secondary,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ),
                  if (detailLabelOpacity > 0)
                    Positioned(
                      top: 55,
                      left: 30,
                      right: 74,
                      child: Opacity(
                        opacity: detailLabelOpacity,
                        child: Text(
                          '课程详情',
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: TextStyle(
                            color: secondary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: top,
                    left: left,
                    right: left,
                    child: Text(
                      course.title,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: titleStyle,
                    ),
                  ),
                  if (metaOpacity > 0)
                    Positioned(
                      top: metaTop,
                      left: left,
                      right: left,
                      child: Opacity(
                        opacity: metaOpacity,
                        child: Text(
                          metaText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: metaStyle,
                        ),
                      ),
                    ),
                  if (detailExtras > 0)
                    Positioned.fill(
                      top: extrasTop,
                      left: 30,
                      right: 30,
                      bottom: 28,
                      child: IgnorePointer(
                        ignoring: p < 0.95,
                        child: Opacity(
                          opacity: detailExtras,
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Divider(color: Color(0x447A93B6)),
                                const SizedBox(height: 16),
                                _DetailRow(
                                  icon: Icons.calendar_today_outlined,
                                  label: '示意安排',
                                  value:
                                      '${demoDays[course.day]} · ${demoSlots[course.slot]} 节',
                                  foreground: foreground,
                                  secondary: secondary,
                                ),
                                _DetailRow(
                                  icon: Icons.location_on_outlined,
                                  label: '地点',
                                  value: course.room,
                                  foreground: foreground,
                                  secondary: secondary,
                                ),
                                _DetailRow(
                                  icon: Icons.person_outline_rounded,
                                  label: '教师',
                                  value: course.teacher,
                                  foreground: foreground,
                                  secondary: secondary,
                                ),
                                const SizedBox(height: 20),
                                Text(
                                  'P0 演示数据 · 仅验证布局与课程卡动效',
                                  style: TextStyle(
                                    color: secondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (onClose != null)
                    Positioned(
                      right: 22,
                      top: 39,
                      child: IconButton.filledTonal(
                        tooltip: '返回课表',
                        onPressed: onClose,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.foreground,
    required this.secondary,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color foreground;
  final Color secondary;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: secondary, size: 19),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: secondary, fontSize: 12)),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
