import 'p2_render_selector.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import 'p2_motion.dart';
import 'p2_motion_snapshot.dart';

/// Horizontal movement is owned by the viewport; vertical children keep their
/// own scroll arena. Progress drives only the small navigation plate.
class P2PrimaryPager extends StatefulWidget {
  const P2PrimaryPager({
    super.key,
    required this.progress,
    required this.onSettled,
    required this.itemBuilder,
    this.initialIndex = 0,
    this.sceneRevision,
    this.pageCount = 4,
  });
  final int pageCount;
  final ValueNotifier<double> progress;
  final ValueChanged<int> onSettled;
  final IndexedWidgetBuilder itemBuilder;
  final int initialIndex;
  final Object? sceneRevision;
  @override
  State<P2PrimaryPager> createState() => P2PrimaryPagerState();
}

class P2PrimaryPagerState extends State<P2PrimaryPager> {
  late final _pages = PageController(initialPage: widget.initialIndex)
    ..addListener(_progress);
  late int _anchor = widget.initialIndex, _settled = widget.initialIndex;
  int? _requested;
  final _moving = ValueNotifier(false);
  final _children = <int, Widget>{};
  int get _last => widget.pageCount - 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Builders may use the shell context, so explicitly track their environment.
    Theme.of(context);
    MediaQuery.of(context);
    Localizations.localeOf(context);
    Directionality.of(context);
    _children.clear();
  }

  @override
  void didUpdateWidget(covariant P2PrimaryPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sceneRevision == null ||
        oldWidget.sceneRevision != widget.sceneRevision) {
      _children.clear();
    }
  }

  Widget _pageFor(BuildContext context, int index) =>
      _children.putIfAbsent(index, () => widget.itemBuilder(context, index));

  bool get _reduced => MediaQuery.disableAnimationsOf(context);

  void _progress() {
    if (_pages.hasClients && _pages.position.hasContentDimensions) {
      widget.progress.value = (_pages.page ?? _settled.toDouble()).clamp(0, _last.toDouble());
    }
  }

  void goTo(int index) {
    if (!_pages.hasClients) return;
    final target = index.clamp(0, _last);
    _requested = target;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_reduced) {
      _pages.jumpToPage(target);
    } else {
      _moving.value = ((_pages.page ?? 0) - target).abs() > .001;
      _pages.animateToPage(
        target,
        duration: Duration(
          milliseconds: ((_pages.page ?? 0) - target).abs() > 1 ? 300 : 260,
        ),
        curve: P2Motion.arrival,
      );
    }
  }

  bool _notification(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is ScrollStartNotification) _moving.value = !_reduced;
    if (n is ScrollStartNotification && n.dragDetails != null) {
      _requested = null;
      _anchor = (_pages.page ?? _settled.toDouble()).round().clamp(0, _last);
    }
    if (n is ScrollEndNotification) {
      if (_requested != null &&
          ((_pages.page ?? 0) - _requested!).abs() > .001) {
        return false;
      }
      final page = (_pages.page ?? _settled.toDouble()).round().clamp(0, _last);
      _moving.value = false;
      _requested = null;
      _anchor = page;
      if (page != _settled) {
        _settled = _anchor = page;
        widget.onSettled(page);
      }
    }
    return false;
  }

  @override
  void dispose() {
    _pages.dispose();
    _moving.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: _notification,
        child: PageView.builder(
          key: const Key('p2-primary-pager'),
          pageSnapping: false,
          controller: _pages,
          physics: _PagerPhysics(
            anchor: () => _anchor,
            requested: () => _requested,
            reduced: _reduced,
            parent: const BouncingScrollPhysics(),
          ),
          itemCount: widget.pageCount,
          itemBuilder: (context, index) => _PagerItem(
            key: ValueKey(index),
            progress: widget.progress,
            moving: _moving,
            index: index,
            reduced: _reduced,
            sceneRevision: widget.sceneRevision,
            child: _pageFor(context, index),
          ),
        ),
      );
}

class _PagerPhysics extends PageScrollPhysics {
  const _PagerPhysics({
    required this.anchor,
    required this.requested,
    required this.reduced,
    super.parent,
  });
  final int Function() anchor;
  final int? Function() requested;
  final bool reduced;
  @override
  _PagerPhysics applyTo(ScrollPhysics? ancestor) => _PagerPhysics(
    anchor: anchor,
    requested: requested,
    reduced: reduced,
    parent: buildParent(ancestor),
  );
  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (position.outOfRange) {
      return super.createBallisticSimulation(position, velocity);
    }
    final width = position.viewportDimension;
    if (width <= 0) return null;
    final page = position.pixels / width;
    final origin = anchor();
    final delta = page - origin;
    final target =
        requested() ??
        (velocity.abs() > 420
            ? (velocity > 0 ? page.floor() + 1 : page.ceil() - 1)
            : delta.abs() >= .25
            ? origin + delta.sign.toInt()
            : origin);
    final endpoint = (target * width).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    final tolerance = toleranceFor(position);
    if ((endpoint - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(
      SpringDescription.withDampingRatio(
        mass: 1,
        stiffness: reduced ? 900 : 330,
        ratio: reduced ? 1 : .96,
      ),
      position.pixels,
      endpoint,
      velocity,
      tolerance: tolerance,
    );
  }
}

class _PagerItem extends StatefulWidget {
  const _PagerItem({
    super.key,
    required this.progress,
    required this.moving,
    required this.index,
    required this.reduced,
    required this.child,
    this.sceneRevision,
  });
  final ValueListenable<double> progress;
  final ValueListenable<bool> moving;
  final int index;
  final bool reduced;
  final Widget child;
  final Object? sceneRevision;
  @override
  State<_PagerItem> createState() => _PagerItemState();
}

class _PagerItemState extends State<_PagerItem>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return P2RenderSelector<(bool, bool)>(
      source: Listenable.merge([widget.progress, widget.moving]),
      select: () {
        final visible = (widget.progress.value - widget.index).abs() < .999;
        return (visible, widget.moving.value && visible);
      },
      child: widget.child,
      builder: (context, state, child) {
        final (visible, moving) = state;
        return TickerMode(
          enabled: visible,
          child: Offstage(
            offstage: !visible,
            child: P2MotionSnapshot(
              enabled: moving,
              inheritMovement: visible,
              sceneRevision: widget.sceneRevision,
              child: child!,
            ),
          ),
        );
      },
    );
  }
}
