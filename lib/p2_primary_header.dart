import 'p2_render_selector.dart';
import 'p2_palette.dart';

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'p2_effects.dart';
import 'local_preferences.dart';
import 'p2_motion.dart';
import 'p2_top_blur.dart';
import 'p2_motion_snapshot.dart';
import 'p2_ui_tokens.dart';

/// Independent scroll positions; the floating header never reserves space.
class P2PrimaryPage extends StatefulWidget {
  const P2PrimaryPage({
    super.key,
    required this.index,
    required this.title,
    required this.child,
    required this.onOffset,
    this.initialOffset = 0,
  });
  final int index;
  final String title;
  final Widget child;
  final double initialOffset;
  final ValueChanged<double> onOffset;
  @override
  State<P2PrimaryPage> createState() => _P2PrimaryPageState();
}

class _P2PrimaryPageState extends State<P2PrimaryPage> {
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: widget.initialOffset,
    keepScrollOffset: false,
  )..addListener(_onScroll);
  late final ValueNotifier<double> _offset = ValueNotifier(
    widget.initialOffset,
  );
  void _onScroll() {
    final value = math.max(0.0, _scroll.offset);
    _offset.value = value;
    widget.onOffset(value);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final style = Theme.of(context).textTheme.headlineMedium!
        .copyWith(fontSize: 32, height: 1.15, fontWeight: FontWeight.w700);
    final measure = TextPainter(
      text: TextSpan(text: widget.title, style: style),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    )..layout();
    final travel = p2ToolbarExtent + measure.height;
    measure.dispose();
    return _PrimaryTitleScope(
      offset: _offset,
      travel: travel,
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          fit: StackFit.expand,
          children: [
            SafeArea(
              bottom: false,
              child: SingleChildScrollView(
                controller: _scroll,
                key: PageStorageKey<int>(widget.index),
                padding: widget.index == 1
                    ? EdgeInsets.fromLTRB(
                        constraints.maxWidth >= 600 ? 24 : 16,
                        p2ToolbarExtent,
                        constraints.maxWidth >= 600 ? 24 : 16,
                        150 + safe.bottom,
                      )
                    : P2Layout.pagePadding(
                        constraints.maxWidth,
                        EdgeInsets.fromLTRB(
                          20,
                          p2ToolbarExtent,
                          20,
                          150 + safe.bottom,
                        ),
                      ),
                child: ConstrainedBox(
                  // Short pages allow one complete title handoff, without scroll hijacking.
                  constraints: BoxConstraints(
                    minHeight: math.max(
                      0,
                      constraints.maxHeight -
                          safe.top -
                          p2ToolbarExtent -
                          150 -
                          safe.bottom +
                          travel +
                          1,
                    ),
                  ),
                  child: RepaintBoundary(child: widget.child),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: P2FloatingScrollHeader(title: widget.title),
            ),
          ],
        ),
      ),
    );
  }
}

/// Secondary pages keep their own scrollables, including reorderable slivers.
class P2SecondaryTitleRegion extends StatefulWidget {
  const P2SecondaryTitleRegion({
    super.key,
    required this.title,
    required this.child,
    required this.titleInset,
    this.backControl,
    this.clearBackground = false,
  });
  final String title;
  final Widget child;
  final double titleInset;
  final Widget? backControl;
  final bool clearBackground;
  @override
  State<P2SecondaryTitleRegion> createState() => _P2SecondaryTitleRegionState();
}

class _P2SecondaryTitleRegionState extends State<P2SecondaryTitleRegion> {
  final ValueNotifier<double> _offset = ValueNotifier(0);
  @override
  void didUpdateWidget(P2SecondaryTitleRegion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.title != widget.title) _offset.value = 0;
  }

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final extent = widget.backControl == null
          ? p2ToolbarExtent
          : p2BackToolbarExtent;
      final measure =
          TextPainter(
            text: TextSpan(
              text: widget.title,
              style: Theme.of(context).textTheme.headlineMedium!.copyWith(
                fontSize: 32,
                height: 1.15,
                fontWeight: FontWeight.w700,
              ),
            ),
            textScaler: MediaQuery.textScalerOf(context),
            textDirection: Directionality.of(context),
          )..layout(
            maxWidth: math.max(
              1,
              constraints.maxWidth -
                  P2Layout.pagePadding(
                    constraints.maxWidth,
                    EdgeInsets.zero,
                  ).horizontal,
            ),
          );
      final travel = measure.height;
      measure.dispose();
      return _PrimaryTitleScope(
        offset: _offset,
        start: math.max(0, widget.titleInset - extent),
        travel: travel,
        child: Stack(
          fit: StackFit.expand,
          children: [
            NotificationListener<ScrollMetricsNotification>(
              onNotification: (n) {
                if (n.depth == 0) {
                  _offset.value = math.max(0.0, n.metrics.pixels);
                }
                return false;
              },
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n.depth == 0) {
                    _offset.value = math.max(0.0, n.metrics.pixels);
                  }
                  return false;
                },
                child: widget.child,
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: P2FloatingScrollHeader(
                title: widget.title,
                clearBackground: widget.clearBackground,
                initialExtent: extent,
                backControl: widget.backControl,
              ),
            ),
          ],
        ),
      );
    },
  );
}

double p2TitleScrollRoom(BuildContext context) {
  final scope = _PrimaryTitleScope.of(context);
  return scope == null ? 0 : scope.start + scope.travel + 1;
}

class _PrimaryTitleScope extends InheritedWidget {
  const _PrimaryTitleScope({
    required this.offset,
    required this.travel,
    this.start = 0,
    required super.child,
  });
  final ValueNotifier<double> offset;
  final double travel;
  final double start;
  double progress(double value) => ((value - start) / travel).clamp(0.0, 1.0);
  static _PrimaryTitleScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PrimaryTitleScope>();
  @override
  bool updateShouldNotify(_PrimaryTitleScope oldWidget) =>
      oldWidget.offset != offset ||
      oldWidget.travel != travel ||
      oldWidget.start != start;
}

/// Filter only the large heading; course and quote text remain sharp.
class P2PrimaryLargeTitle extends StatelessWidget {
  const P2PrimaryLargeTitle({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final scope = _PrimaryTitleScope.of(context);
    if (scope == null) return child;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final glass = P2EffectsScope.enabledOf(context);
    return P2RenderSelector<double>(
      source: scope.offset,
      select: () => scope.progress(scope.offset.value),
      child: child,
      builder: (context, p, child) {
        final eased = P2Motion.glide.transform(p);
        final opacity = reduced ? (p < 1 ? 1.0 : 0.0) : 1 - eased;
        final sigma = glass && !reduced ? 5 * eased : 0.0;
        return ExcludeSemantics(
          excluding: reduced ? p >= 1 : p >= .50,
          child: Opacity(
            key: const Key('p2-large-title-opacity'),
            opacity: opacity,
            child: ImageFiltered(
              key: const Key('p2-large-title-depth'),
              enabled: sigma > .01 && opacity > 0,
              imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

class P2FloatingScrollHeader extends StatelessWidget {
  const P2FloatingScrollHeader({
    super.key,
    required this.title,
    this.initialExtent = p2ToolbarExtent,
    this.backControl,
    this.clearBackground = false,
  });
  final String title;
  final double initialExtent;
  final Widget? backControl;
  final bool clearBackground;
  @override
  Widget build(BuildContext context) {
    final scope = _PrimaryTitleScope.of(context)!;
    final top = MediaQuery.paddingOf(context).top;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final glass = P2EffectsScope.enabledOf(context);
    final highQuality =
        P2EffectsScope.qualityOf(context) == GaussianQuality.high;
    // Keep the accepted lower edge. Start high-quality decay sooner within
    // this same footprint; standard retains its existing opacity-fade bounds.
    final fadeExtent = highQuality ? 48.0 : p2PrimaryFadeExtent;
    final style = Theme.of(context).textTheme.titleMedium!
        .copyWith(fontSize: 20, fontWeight: FontWeight.w600, height: 1.2);
    final measure = TextPainter(
      text: TextSpan(text: title, style: style),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    )..layout();
    final bar = math.max(
      backControl == null ? 44.0 : p2BackToolbarExtent,
      measure.height + 12,
    );
    measure.dispose();
    return P2RenderSelector<double>(
      source: scope.offset,
      select: () => clearBackground
          ? scope.offset.value.clamp(
              0.0,
              math.max(56.0, scope.start + scope.travel),
            )
          : scope.progress(scope.offset.value),
      builder: (context, value, _) {
        final p = clearBackground ? scope.progress(value) : value;
        final coverStrength = clearBackground
            ? Curves.easeOutCubic.transform((value / 56).clamp(0.0, 1.0))
            : 1.0;
        final phase = reduced
            ? (p < 1 ? 0.0 : 1.0)
            : P2Motion.glide.transform(p);
        final alpha = reduced
            ? phase
            : P2Motion.glide.transform(((p - .20) / .70).clamp(0.0, 1.0));
        final startHeight = top + initialExtent;
        final height = ui.lerpDouble(
          startHeight,
          top + bar + (glass ? fadeExtent : 0),
          phase,
        )!;
        final fullEnd = ui.lerpDouble(
          backControl == null
              ? math.max(0.0, startHeight - p2PrimaryFadeExtent)
              : top + 40,
          top + bar + (glass && highQuality ? 6 : 0),
          phase,
        )!;
        return P2CachedMaterial(
          contentRevision: (
            title,
            height,
            fullEnd,
            alpha,
            glass,
            highQuality,
            clearBackground,
            coverStrength,
          ),
          child: SizedBox(
            height: height,
            child: Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: clearBackground
                        ? SizedBox.expand(
                            key: const Key('profile-clear-header-background'),
                            child: glass
                                ? P2ProgressiveTopBackdrop(
                                    fullBlurEnd: fullEnd,
                                    strength: coverStrength,
                                  )
                                : DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          P2Palette.of(context).background
                                              .withValues(
                                                alpha: .96 * coverStrength,
                                              ),
                                          Colors.transparent,
                                        ],
                                      ),
                                    ),
                                  ),
                          )
                        : glass
                        ? P2ProgressiveTopBackdrop(fullBlurEnd: fullEnd)
                        : ColoredBox(
                            key: const Key('p2-top-opaque'),
                            color: P2Palette.of(context).background,
                          ),
                  ),
                ),
                Positioned(
                  top: top,
                  left: backControl == null ? 16 : 78,
                  right: 16,
                  height: bar,
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      excluding: reduced ? p < 1 : p < .50,
                      child: Opacity(
                        key: const Key('p2-small-title-opacity'),
                        opacity: alpha,
                        child: Transform.translate(
                          key: const Key('p2-small-title-travel'),
                          offset: Offset(0, reduced ? 0 : 8 * (1 - alpha)),
                          child: ImageFiltered(
                            key: const Key('p2-small-title-depth'),
                            enabled:
                                glass && !reduced && alpha > 0 && alpha < 1,
                            imageFilter: ui.ImageFilter.blur(
                              sigmaX: glass && !reduced
                                  ? 4.5 * (1 - alpha) * (1 - alpha)
                                  : 0,
                              sigmaY: glass && !reduced
                                  ? 4.5 * (1 - alpha) * (1 - alpha)
                                  : 0,
                            ),
                            child: alpha == 0
                                ? const SizedBox.shrink()
                                : Align(
                                    alignment: Alignment.centerLeft,
                                    child: Semantics(
                                      header: true,
                                      child: Text(
                                        title,
                                        key: const Key('p2-collapsed-title'),
                                        style: style,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (backControl != null)
                  Positioned(
                    top: top + 6,
                    left: 18,
                    right: 18,
                    child: backControl!,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
