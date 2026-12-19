import 'package:flutter/material.dart';

import '../p2_haptics.dart';
import '../p2_palette.dart';

/// One step of a guided flow.
class R12FlowStep {
  const R12FlowStep({
    required this.title,
    required this.done,
    required this.body,
    this.hint,
    this.icon,
    this.leading,
    this.optional = false,
  });

  /// Animated leading glyph; wins over [icon].
  final Widget? leading;
  final String title;
  final String? hint;
  final IconData? icon;
  final bool done, optional;
  final Widget body;
}

/// R12c: a visual, one-step-at-a-time guide. The first unfinished step is
/// open and highlighted; finished steps collapse to a check; later steps are
/// dimmed with a one-line hint. A segmented progress bar shows how far along
/// the user is. Any step header can be tapped to peek at it.
class R12StepFlow extends StatefulWidget {
  const R12StepFlow({super.key, required this.steps, this.doneMessage});
  final List<R12FlowStep> steps;
  final String? doneMessage;
  @override
  State<R12StepFlow> createState() => _R12StepFlowState();
}

class _R12StepFlowState extends State<R12StepFlow> {
  int? _peek;

  int get _current {
    for (var i = 0; i < widget.steps.length; i++) {
      if (!widget.steps[i].done && !widget.steps[i].optional) return i;
    }
    for (var i = 0; i < widget.steps.length; i++) {
      if (!widget.steps[i].done) return i;
    }
    return widget.steps.length;
  }

  @override
  void didUpdateWidget(R12StepFlow old) {
    super.didUpdateWidget(old);
    // When a step completes, follow the user to the next one.
    final before = old.steps.where((s) => s.done).length;
    final now = widget.steps.where((s) => s.done).length;
    if (now != before) _peek = null;
    if (now > before) P2HapticScope.confirmed(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final steps = widget.steps;
    final current = _current;
    final done = steps.where((s) => s.done).length;
    final all = current >= steps.length;
    final dur = reduce ? Duration.zero : const Duration(milliseconds: 360);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Flexible(
              child: AnimatedSwitcher(
                duration: dur,
                transitionBuilder: (c, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, .3),
                      end: Offset.zero,
                    ).animate(a),
                    child: c,
                  ),
                ),
                child: Text(
                  all
                      ? (widget.doneMessage ?? '全部完成')
                      : '第 ${current + 1} 步 · 共 ${steps.length} 步',
                  key: ValueKey(all ? -1 : current),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: all ? p.navSelected : p.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$done/${steps.length}',
              style: TextStyle(fontSize: 13, color: p.muted),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (var i = 0; i < steps.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: AnimatedContainer(
                  duration: dur,
                  curve: Curves.easeOutCubic,
                  height: 6,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    color: steps[i].done
                        ? p.navSelected
                        : i == current
                        ? p.navSelected.withValues(alpha: .35)
                        : p.line,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 18),
        for (var i = 0; i < steps.length; i++)
          _StepRow(
            key: ValueKey('r12-step-$i'),
            index: i,
            step: steps[i],
            current: i == current,
            open: _peek == null ? i == current : _peek == i,
            last: i == steps.length - 1,
            duration: dur,
            onHeader: () =>
                setState(() => _peek = (_peek ?? current) == i ? -1 : i),
          ),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    super.key,
    required this.index,
    required this.step,
    required this.current,
    required this.open,
    required this.last,
    required this.duration,
    required this.onHeader,
  });
  final int index;
  final R12FlowStep step;
  final bool current, open, last;
  final Duration duration;
  final VoidCallback onHeader;
  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    final future = !step.done && !current;
    // Connector drawn behind the row (no IntrinsicHeight: it fights
    // AnimatedSize and asserted in widget tests).
    return Stack(
      children: [
        if (!last)
          Positioned(
            left: 16,
            top: 38,
            bottom: 4,
            width: 2,
            child: AnimatedContainer(
              duration: duration,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(1),
                color: step.done ? p.navSelected : p.line,
              ),
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 34,
              child: _Badge(
                number: index + 1,
                done: step.done,
                current: current,
                duration: duration,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: last ? 0 : 18),
                child: AnimatedOpacity(
                  duration: duration,
                  opacity: future && !open ? .55 : 1,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: onHeader,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              if (step.icon != null) ...[
                                Icon(step.icon, size: 20, color: p.ink),
                                const SizedBox(width: 8),
                              ],
                              Expanded(
                                child: Text(
                                  step.title,
                                  style: TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: current
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: p.ink,
                                  ),
                                ),
                              ),
                              if (step.optional && !step.done)
                                Text(
                                  '可选',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: p.muted,
                                  ),
                                ),
                              if (step.done)
                                Text(
                                  '已完成',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: p.navSelected,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      if (!open && step.hint != null && !step.done)
                        Text(
                          step.hint!,
                          style: TextStyle(fontSize: 12.5, color: p.muted),
                        ),
                      _MaybeAnimatedSize(
                        duration: duration,
                        child: open
                            ? Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: p.surface,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: current
                                          ? p.navSelected.withValues(alpha: .35)
                                          : p.line,
                                    ),
                                  ),
                                  child: Material(
                                    type: MaterialType.transparency,
                                    child: step.body,
                                  ),
                                ),
                              )
                            : const SizedBox(width: double.infinity),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Number badge that morphs into a check with a small overshoot; the
/// current step carries a soft breathing halo.
class _Badge extends StatefulWidget {
  const _Badge({
    required this.number,
    required this.done,
    required this.current,
    required this.duration,
  });
  final int number;
  final bool done, current;
  final Duration duration;
  @override
  State<_Badge> createState() => _BadgeState();
}

class _BadgeState extends State<_Badge> with SingleTickerProviderStateMixin {
  late final AnimationController _halo = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_Badge old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final run =
        widget.current &&
        !widget.done &&
        !MediaQuery.disableAnimationsOf(context);
    if (run && !_halo.isAnimating) {
      _halo.repeat();
    } else if (!run && _halo.isAnimating) {
      _halo.stop();
      _halo.value = 0;
    }
  }

  @override
  void dispose() {
    _halo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    final filled = widget.done || widget.current;
    return SizedBox(
      width: 34,
      height: 34,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (widget.current && !widget.done)
            AnimatedBuilder(
              animation: _halo,
              builder: (context, _) {
                final t = Curves.easeOut.transform(_halo.value);
                return Container(
                  width: 28 + 10 * t,
                  height: 28 + 10 * t,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.navSelected.withValues(alpha: .22 * (1 - t)),
                  ),
                );
              },
            ),
          AnimatedContainer(
            duration: widget.duration,
            curve: Curves.easeOutCubic,
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: filled ? p.navSelected : Colors.transparent,
              border: Border.all(
                color: filled ? p.navSelected : p.line,
                width: 1.5,
              ),
            ),
            child: AnimatedSwitcher(
              duration: widget.duration,
              switchInCurve: Curves.elasticOut,
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: widget.done
                  ? const Icon(
                      Icons.check_rounded,
                      key: ValueKey('done'),
                      size: 18,
                      color: Colors.white,
                    )
                  : Text(
                      '${widget.number}',
                      key: const ValueKey('n'),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: filled ? Colors.white : p.muted,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// R12c: a quiet collapsible section for advanced/diagnostic content, so a
/// settings page leads with the few things a person actually needs.
class R12Fold extends StatefulWidget {
  const R12Fold({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.initiallyOpen = false,
  });
  final String title;
  final String? subtitle;
  final Widget child;
  final bool initiallyOpen;

  /// Legacy widget tests drive controls that now live inside folds.
  @visibleForTesting
  static bool debugOpenAll = false;
  @override
  State<R12Fold> createState() => _R12FoldState();
}

class _R12FoldState extends State<R12Fold> {
  late bool _open = widget.initiallyOpen || R12Fold.debugOpenAll;
  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final dur = reduce ? Duration.zero : const Duration(milliseconds: 320);
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.line, width: .8),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: widget.key is ValueKey<String>
                  ? Key('${(widget.key! as ValueKey<String>).value}-header')
                  : null,
              borderRadius: BorderRadius.circular(20),
              onTap: () {
                P2HapticScope.selection(context);
                setState(() => _open = !_open);
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: p.ink,
                            ),
                          ),
                          if (widget.subtitle != null)
                            Text(
                              widget.subtitle!,
                              style: TextStyle(fontSize: 12.5, color: p.muted),
                            ),
                        ],
                      ),
                    ),
                    AnimatedRotation(
                      turns: _open ? .5 : 0,
                      duration: dur,
                      curve: Curves.easeOutCubic,
                      child: Icon(Icons.expand_more_rounded, color: p.muted),
                    ),
                  ],
                ),
              ),
            ),
            _MaybeAnimatedSize(
              duration: dur,
              child: _open
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: widget.child,
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}

class _MaybeAnimatedSize extends StatelessWidget {
  const _MaybeAnimatedSize({required this.duration, required this.child});
  final Duration duration;
  final Widget child;
  @override
  Widget build(BuildContext context) => duration == Duration.zero
      ? child
      : AnimatedSize(
          duration: duration,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: child,
        );
}
