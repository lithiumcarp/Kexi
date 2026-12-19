import 'p2_palette.dart';
import 'p2_course_colors.dart';

import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'domain/calendar.dart';
import 'domain/occurrence_resolver.dart';
import 'p2_forms.dart';
import 'p2_motion.dart';
import 'p2_store.dart';

int p2GridTitleLines(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 14 ? 8 : 3;
int _gridRoomLines(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(8) > 11.2 ? 6 : 2;

// Use the same measured height in the seven-column rows and their Hero sources.
double p2GridCardHeight(
  BuildContext context,
  ResolvedOccurrence item,
  double width,
) {
  final painter = TextPainter(
    text: TextSpan(
      text: item.compactTitle,
      style: DefaultTextStyle.of(context).style
          .copyWith(fontSize: 12, height: 1.17, fontWeight: FontWeight.w800),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: p2GridTitleLines(context),
    ellipsis: '…',
  )..layout(maxWidth: (width - 10).clamp(1.0, double.infinity));
  var roomHeight = 0.0;
  if (item.room != null) {
    final roomPainter = TextPainter(
      text: TextSpan(
        text: item.room,
        style: DefaultTextStyle.of(context).style
            .copyWith(fontSize: 9.5, height: 1.25),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: _gridRoomLines(context),
      ellipsis: '…',
    )..layout(maxWidth: (width - 10).clamp(1.0, double.infinity));
    roomHeight = roomPainter.height;
    roomPainter.dispose();
  }
  final height =
      8 + painter.height + (item.room == null ? 10 : 8 + roomHeight + 10);
  painter.dispose();
  return height.clamp(64.0, double.infinity);
}

class P2OccurrenceCard extends StatefulWidget {
  const P2OccurrenceCard({
    super.key,
    required this.store,
    required this.occurrence,
    required this.heroTag,
    this.grid = false,
    this.featured = false,
    this.embedded = false,
    this.timeline = false,
    this.highlighted = true,
    this.group = const [],
    this.day = false,
  });

  final P2Store store;
  final ResolvedOccurrence occurrence;

  /// R13: the back-to-back periods this card stands for (merged block).
  final List<ResolvedOccurrence> group;
  final String heroTag;
  final bool grid;
  final bool featured;
  final bool embedded;
  final bool timeline;
  final bool highlighted;

  /// R13: single-day timeline block (fills its slot, time in the bottom row).
  final bool day;

  @override
  State<P2OccurrenceCard> createState() => _P2OccurrenceCardState();
}

class _P2OccurrenceCardState extends State<P2OccurrenceCard> {
  bool _opening = false;
  double _detailScrollOffset = 0;

  double _height(BuildContext context, double width) {
    if (widget.grid) return p2GridCardHeight(context, widget.occurrence, width);
    final scaler = MediaQuery.textScalerOf(context);
    final painter = TextPainter(
      text: TextSpan(
        text: widget.occurrence.title,
        style: DefaultTextStyle.of(context).style.copyWith(
          fontSize: widget.featured ? 25 : 17,
          height: 1.17,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: (width - 34).clamp(1.0, double.infinity));
    // Match the surface's 17dp top/13dp bottom and reserve a real text gap.
    final closedTop = widget.featured ? 28 + scaler.scale(12) * 1.5 : 17;
    final closedBottom = widget.featured ? 24 : 13;
    final height =
        closedTop +
        painter.height +
        8 +
        scaler.scale(widget.featured ? 18 : 12) * 1.5 +
        closedBottom;
    painter.dispose();
    return height.clamp(80.0, double.infinity);
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    widget.store.haptics.selection(
      enabled: widget.store.preferences.hapticFeedback,
    );
    final messenger = ScaffoldMessenger.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final scroll = ScrollController();
    _detailScrollOffset = 0;
    scroll.addListener(() {
      if (scroll.hasClients) _detailScrollOffset = scroll.offset;
    });
    final saveBefore = widget.store.saveSequence;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final route = PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: reduced
          ? Duration.zero
          : const Duration(milliseconds: 340),
      reverseTransitionDuration: reduced
          ? Duration.zero
          : const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) => P2DetailPage(
        store: widget.store,
        occurrence: widget.occurrence,
        group: widget.group,
        heroTag: widget.heroTag,
        backdropAnimation: animation,
        reduceMotion: reduced,
        scrollController: scroll,
      ),
      transitionsBuilder: (context, animation, secondaryAnimation, child) =>
          child,
    );
    await Navigator.of(context).push<void>(route);
    // Keep flight state alive until the return overlay has been removed.
    await route.completed;
    _opening = false;
    scroll.dispose();
    if (widget.store.saveSequence != saveBefore) {
      showP2SavedWithMessenger(
        messenger,
        widget.store.saveMessage,
        bottom,
        undo: widget.store.saveUndo,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final slots = widget.group.isEmpty ? [widget.occurrence] : widget.group;
    final timeLabels = [
      for (final slot in slots)
        '${formatClock(slot.startMinute)}–${formatClock(slot.endMinute)}',
    ];
    return Semantics(
      button: true,
      // R12f: TalkBack hears the room too - the one thing a student
      // checks between classes.
      label:
          '${widget.occurrence.title}，${timeLabels.join('，')}'
          '${(widget.occurrence.room ?? '').trim().isEmpty ? '' : '，${widget.occurrence.room!.trim()}'}'
          '，查看课程详情',
      child: GestureDetector(
        onTap: _open,
        behavior: HitTestBehavior.opaque,
        child: P2SavePulse(
          sequence: widget.store.feedbackMatches(widget.occurrence)
              ? widget.store.saveSequence
              : 0,
          child: LayoutBuilder(
            builder: (context, constraints) => SizedBox(
              // The R11 grid sizes its blocks (merged periods); fill them.
              height:
                  (widget.grid || widget.day) && constraints.hasBoundedHeight
                  ? constraints.maxHeight
                  : _height(context, constraints.maxWidth),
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
                        // The pop Hero may detach its scroll view before this
                        // builder runs. Use the continuously cached position.
                        final offset = direction == HeroFlightDirection.pop
                            ? _detailScrollOffset
                            : 0.0;
                        return AnimatedBuilder(
                          animation: animation,
                          builder: (context, child) => P2CourseSurface(
                            key: const Key('p2-course-flight'),
                            occurrence: widget.occurrence,
                            progress: animation.value.clamp(0.0, 1.0),
                            grid: widget.grid,
                            featured: widget.featured,
                            timeline: widget.timeline,
                            day: widget.day,
                            timeLabels: timeLabels,
                            highlighted: widget.highlighted,
                            flightScrollOffset: offset * animation.value,
                            week: widget.store.snapshot?.term?.weekOf(
                              widget.occurrence.actualDate,
                            ),
                          ),
                        );
                      },
                  placeholderBuilder: (context, size, child) =>
                      SizedBox.fromSize(
                        size: size,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: P2CourseColors(
                              widget.occurrence.colorValue,
                              Theme.of(context).brightness,
                            ).background,
                            borderRadius: BorderRadius.circular(
                              widget.grid ? 8 : 16,
                            ),
                          ),
                        ),
                      ),
                  child: P2CourseSurface(
                    occurrence: widget.occurrence,
                    progress: 0,
                    embedded: widget.embedded,
                    grid: widget.grid,
                    featured: widget.featured,
                    timeline: widget.timeline,
                    day: widget.day,
                    timeLabels: timeLabels,
                    highlighted: widget.highlighted,
                    week: widget.store.snapshot?.term?.weekOf(
                      widget.occurrence.actualDate,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class P2DetailPage extends StatelessWidget {
  const P2DetailPage({
    super.key,
    required this.store,
    required this.occurrence,
    required this.heroTag,
    required this.backdropAnimation,
    required this.reduceMotion,
    this.scrollController,
    this.group = const [],
  });

  final P2Store store;
  final ResolvedOccurrence occurrence;

  /// R13: merged back-to-back periods (see P2SinglePage.group).
  final List<ResolvedOccurrence> group;
  final String heroTag;
  final Animation<double> backdropAnimation;
  final bool reduceMotion;
  final ScrollController? scrollController;

  Future<void> _openEditor(BuildContext context, Widget page) async {
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    final route = MaterialPageRoute<bool>(builder: (_) => page);
    final updated = await Navigator.of(context).push<bool>(route);
    await route.completed;
    if (updated == true && context.mounted) Navigator.of(context).pop();
  }

  /// The block as one span (first start to last end) for the header, so a
  /// merged "· 2 节" card no longer opens on the first period's time only.
  ResolvedOccurrence get _shown {
    if (group.length < 2) return occurrence;
    final sorted = [...group]
      ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
    final o = occurrence;
    return ResolvedOccurrence(
      originId: o.originId,
      courseId: o.courseId,
      title: o.title,
      actualDate: o.actualDate,
      startMinute: sorted.first.startMinute,
      endMinute: sorted.last.endMinute,
      ruleId: o.ruleId,
      room: o.room,
      teacher: o.teacher,
      colorValue: o.colorValue,
      iconKey: o.iconKey,
      originalDate: o.originalDate,
      shortTitle: o.shortTitle,
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final merged = group.length > 1;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          Positioned.fill(
            child: P2LiveBackdrop(
              animation: backdropAnimation,
              filterKey: const Key('p2-detail-blur'),
              dim: dark ? 0.3 : 0.13,
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: HeroMode(
                enabled: !reduceMotion,
                child: Hero(
                  tag: heroTag,
                  transitionOnUserGestures: true,
                  child: P2CourseSurface(
                    occurrence: _shown,
                    progress: 1,
                    week: store.snapshot?.term?.weekOf(occurrence.actualDate),
                    onClose: () => Navigator.of(context).maybePop(),
                    scrollController: scrollController,
                    actions: FadeTransition(
                      opacity: backdropAnimation,
                      child: Card(
                        color: P2Palette.of(context).surface,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                '修改范围',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 5),
                              if (merged && occurrence.ruleId != null)
                                Padding(
                                  key: const Key('p2-detail-merged-hint'),
                                  padding: const EdgeInsets.fromLTRB(
                                    4,
                                    0,
                                    4,
                                    6,
                                  ),
                                  child: Text(
                                    '这是连上的 ${group.length} 节，“只改这一次”会同时应用到这 ${group.length} 节。',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.45,
                                      color: P2Palette.of(context).muted,
                                    ),
                                  ),
                                ),
                              if (occurrence.ruleId != null) ...[
                                ListTile(
                                  dense: true,
                                  leading: const Icon(Icons.event_rounded),
                                  title: const Text('只改这一次'),
                                  onTap: () => _openEditor(
                                    context,
                                    P2SinglePage(
                                      store: store,
                                      occurrence: occurrence,
                                      group: group,
                                    ),
                                  ),
                                ),
                                ListTile(
                                  dense: true,
                                  leading: const Icon(Icons.repeat_rounded),
                                  title: const Text('修改这条安排'),
                                  onTap: () => _openEditor(
                                    context,
                                    P2MeetingPage(
                                      store: store,
                                      editingRuleId: occurrence.ruleId,
                                    ),
                                  ),
                                ),
                              ] else
                                ListTile(
                                  dense: true,
                                  leading: const Icon(
                                    Icons.event_available_rounded,
                                  ),
                                  title: const Text('修改这次补课'),
                                  onTap: () => _openEditor(
                                    context,
                                    P2MakeupPage(
                                      store: store,
                                      editingId: occurrence.originId,
                                    ),
                                  ),
                                ),
                              ListTile(
                                dense: true,
                                leading: const Icon(Icons.edit_note_rounded),
                                title: const Text('修改课程基本信息'),
                                onTap: () => _openEditor(
                                  context,
                                  P2CoursePage(
                                    store: store,
                                    courseId: occurrence.courseId,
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
  }
}

class _DayCourseFooter extends StatelessWidget {
  const _DayCourseFooter({
    required this.room,
    required this.times,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.roomLines,
  });

  final String room;
  final List<String> times;
  final Color ink, muted, accent;
  final int roomLines;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final timeWidth = MediaQuery.textScalerOf(context).scale(79) + 12;
      final stack = times.length > 1 && constraints.maxWidth < timeWidth + 64;
      final roomLabel = Text(
        room.isEmpty ? '地点未填写' : room,
        maxLines: stack ? 1 : roomLines,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: room.isEmpty ? muted : ink,
          fontSize: 12,
          height: 1.25,
          fontWeight: FontWeight.w600,
        ),
      );
      if (times.isEmpty) return roomLabel;
      final schedule = ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: stack ? constraints.maxWidth : constraints.maxWidth * .72,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: accent.withValues(alpha: .13),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < times.length; i++)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 3),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        times[i],
                        maxLines: 1,
                        style: TextStyle(
                          color: ink,
                          fontSize: 11,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
      if (stack) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            roomLabel,
            const SizedBox(height: 3),
            Align(alignment: AlignmentDirectional.centerEnd, child: schedule),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: roomLabel),
          const SizedBox(width: 6),
          schedule,
        ],
      );
    },
  );
}

class P2CourseSurface extends StatelessWidget {
  const P2CourseSurface({
    super.key,
    required this.occurrence,
    required this.progress,
    this.grid = false,
    this.featured = false,
    this.embedded = false,
    this.timeline = false,
    this.day = false,
    this.timeLabels = const [],
    this.highlighted = true,
    this.week,
    this.onClose,
    this.scrollController,
    this.flightScrollOffset = 0,
    this.actions,
  });

  final ResolvedOccurrence occurrence;
  final double progress;
  final bool grid;
  final bool featured;
  final bool embedded;
  final bool timeline;

  /// Each period stays readable in a merged single-day block.
  final bool day;
  final List<String> timeLabels;
  final bool highlighted;
  final int? week;
  final VoidCallback? onClose;
  final ScrollController? scrollController;
  final double flightScrollOffset;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final colors = P2CourseColors(
      occurrence.colorValue,
      Theme.of(context).brightness,
    );
    final base = colors.background;
    final ink = colors.ink;
    final muted = colors.muted;
    final p = progress.clamp(0.0, 1.0);
    final closed = base;
    final surface = Color.lerp(closed, base, p)!;
    final courseAccent = colors.accent;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        // Keep the grid typography on one interpolation path for the whole
        // Hero flight. Switching it at a width threshold made the title jump.
        final compact = grid;
        final left = lerpDouble(
          compact
              ? 6
              : day
              ? 12
              : 17,
          28,
          p,
        )!;
        final top =
            lerpDouble(
              compact
                  ? 8
                  : day
                  ? 10
                  : featured
                  ? 28 + MediaQuery.textScalerOf(context).scale(12) * 1.5
                  : 17,
              72,
              p,
            )! -
            flightScrollOffset;
        final titleSize = lerpDouble(
          compact
              ? 12
              : day
              ? 15
              : featured
              ? 25
              : 17,
          30,
          p,
        )!;
        // Grid blocks fit as many title lines as their (merged) height allows
        // after leaving room for the location line.
        final scaler = MediaQuery.textScalerOf(context);
        final fitLines = constraints.hasBoundedHeight
            ? ((constraints.maxHeight -
                          16 -
                          (occurrence.room == null
                              ? 0
                              : scaler.scale(9.5) * 1.25 + 4)) /
                      (scaler.scale(12) * 1.17))
                  .floor()
                  .clamp(1, 8)
            : p2GridTitleLines(context);
        // R13 day block: the room gets two 12sp lines once the slot is tall
        // enough; the title fits whatever height is left above it.
        final roomLines =
            day &&
                constraints.hasBoundedHeight &&
                constraints.maxHeight >=
                    18 + scaler.scale(15) * 1.17 + 6 + scaler.scale(12) * 2.5
            ? 2
            : 1;
        final dayTitleLines = constraints.hasBoundedHeight
            ? ((constraints.maxHeight -
                          18 -
                          6 -
                          scaler.scale(12) * 1.25 * roomLines) /
                      (scaler.scale(15) * 1.17))
                  .floor()
                  .clamp(1, 3)
            : 2;
        final titleMaxLines = p > 0.75
            ? 5
            : compact
            ? fitLines
            : day
            ? dayTitleLines
            : 2;
        // R13: the day block's title yields the top-right corner to the
        // subject badge, and takes the width back as the card opens.
        final titleRight = day ? lerpDouble(left + 28, left, p)! : left;
        final titleStyle = TextStyle(
          color: ink,
          fontSize: titleSize,
          height: 1.17,
          fontWeight: FontWeight.w800,
        );
        final titlePainter =
            TextPainter(
              text: TextSpan(
                text: compact && p < .5
                    ? occurrence.compactTitle
                    : occurrence.title,
                style: titleStyle,
              ),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
              maxLines: titleMaxLines,
              ellipsis: '…',
            )..layout(
              maxWidth: (width - left - titleRight).clamp(1.0, double.infinity),
            );
        final titleHeight = titlePainter.height;
        final measuredTitleEnd = top + titleHeight + 28;
        titlePainter.dispose();
        final minimumDetailsTop = 72.0 - flightScrollOffset;
        final detailsTop = measuredTitleEnd > minimumDetailsTop
            ? measuredTitleEnd
            : minimumDetailsTop;
        final settled = onClose != null && p == 1;
        final title = Text(
          compact && p < .5 ? occurrence.compactTitle : occurrence.title,
          maxLines: titleMaxLines,
          overflow: TextOverflow.ellipsis,
          style: titleStyle,
        );
        final metadata = _metadata(ink, muted);
        final detailsOpacity =
            ((p - 0.65) / 0.28).clamp(0.0, 1.0) *
            ((width - 240) / 50).clamp(0.0, 1.0);
        return Material(
          color: Colors.transparent,
          child: ClipRRect(
            clipBehavior: embedded && p == 0 ? Clip.none : Clip.antiAlias,
            borderRadius: BorderRadius.circular(
              lerpDouble(
                grid
                    ? 8
                    : featured
                    ? 21
                    : day
                    ? 16
                    : timeline
                    ? 0
                    : 16,
                29,
                p,
              )!,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: grid
                    ? Border.all(
                        color: courseAccent.withValues(alpha: .14 * (1 - p)),
                        width: .7,
                      )
                    : null,
                gradient: embedded && p == 0
                    ? null
                    : LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          surface,
                          Color.lerp(
                            surface,
                            P2Palette.of(context).surface,
                            0.64 * p,
                          )!,
                        ],
                      ),
              ),
              child: Stack(
                children: [
                  if (featured && p < .72)
                    Positioned(
                      right: 17,
                      bottom: 13,
                      child: Opacity(
                        opacity: (1 - p / .72).clamp(0.0, 1.0),
                        child: const Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                        ),
                      ),
                    ),
                  if (featured && p < .72)
                    Positioned(
                      top: 16,
                      left: left,
                      right: left,
                      child: Opacity(
                        opacity: (1 - p / .72).clamp(0.0, 1.0),
                        child: Text(
                          '${formatClock(occurrence.startMinute)} – ${formatClock(occurrence.endMinute)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                      ),
                    ),
                  if (!settled)
                    Positioned(
                      left: left,
                      right: titleRight,
                      top: top,
                      child: title,
                    ),
                  if (day && p < 0.72)
                    Positioned(
                      left: left,
                      right: left,
                      bottom: 8,
                      child: Opacity(
                        opacity: (1 - p / 0.72).clamp(0.0, 1.0),
                        child: _DayCourseFooter(
                          room: occurrence.room?.trim() ?? '',
                          times: timeLabels,
                          ink: ink,
                          muted: muted,
                          accent: courseAccent,
                          roomLines: roomLines,
                        ),
                      ),
                    ),
                  if (compact && occurrence.room != null && p < 0.72)
                    Positioned(
                      left: left,
                      right: left,
                      bottom: 7,
                      child: Opacity(
                        opacity: (1 - p / .72).clamp(0.0, 1.0),
                        child: Text(
                          occurrence.room!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: muted,
                            fontSize: 9.5,
                            height: 1.25,
                          ),
                        ),
                      ),
                    ),
                  if (!compact && !day && p < 0.72)
                    Positioned(
                      left: left,
                      right: featured ? left + 26 : left,
                      bottom: featured ? 24 : 13,
                      child: Opacity(
                        opacity: (1 - p / 0.72).clamp(0.0, 1.0),
                        child: timeline || featured
                            ? Row(
                                children: [
                                  Flexible(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: courseAccent.withValues(
                                          alpha: .13,
                                        ),
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.location_on_outlined,
                                            size: featured ? 18 : 13,
                                            color: courseAccent,
                                          ),
                                          const SizedBox(width: 3),
                                          Flexible(
                                            child: Text(
                                              occurrence.room ?? '地点未填写',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: ink,
                                                fontSize: featured ? 18 : 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (occurrence.teacher != null) ...[
                                    const SizedBox(width: 7),
                                    Flexible(
                                      child: Text(
                                        occurrence.teacher!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              )
                            : Text(
                                timeline || featured
                                    ? '${occurrence.room ?? '地点未填写'} · ${occurrence.teacher ?? '教师未填写'}'
                                    : '${formatClock(occurrence.startMinute)}–${formatClock(occurrence.endMinute)}${occurrence.room == null ? '' : ' · ${occurrence.room}'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: muted, fontSize: 12),
                              ),
                      ),
                    ),
                  if (settled)
                    Positioned(
                      left: left,
                      right: left,
                      top: top,
                      bottom: 16,
                      child: SingleChildScrollView(
                        key: const Key('p2-detail-scroll'),
                        controller: scrollController,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            title,
                            SizedBox(height: detailsTop - top - titleHeight),
                            metadata,
                            if (actions != null) ...[
                              const SizedBox(height: 24),
                              actions!,
                            ],
                          ],
                        ),
                      ),
                    ),
                  if (detailsOpacity > 0 && !settled)
                    Positioned(
                      left: 28,
                      right: 28,
                      top: detailsTop,
                      child: Opacity(opacity: detailsOpacity, child: metadata),
                    ),
                  if (onClose != null)
                    Positioned(
                      right: 14,
                      top: 14,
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

  Widget _metadata(Color ink, Color muted) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '${occurrence.actualDate.iso}  ·  ${p2Weekdays[occurrence.actualDate.weekday - 1]}'
        '${week == null ? '' : '  ·  第 $week 教学周'}',
        style: TextStyle(color: muted, fontSize: 15),
      ),
      const SizedBox(height: 17),
      Text(
        '${formatClock(occurrence.startMinute)}–${formatClock(occurrence.endMinute)}',
        style: TextStyle(color: ink, fontSize: 22, fontWeight: FontWeight.w700),
      ),
      if (occurrence.room != null) ...[
        const SizedBox(height: 18),
        Text(
          '地点  ${occurrence.room}',
          style: TextStyle(color: ink, fontSize: 16),
        ),
      ],
      if (occurrence.teacher != null) ...[
        const SizedBox(height: 10),
        Text(
          '教师  ${occurrence.teacher}',
          style: TextStyle(color: ink, fontSize: 16),
        ),
      ],
    ],
  );
}
