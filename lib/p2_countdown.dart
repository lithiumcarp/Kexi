import 'dart:async';

import 'package:flutter/material.dart';

import 'domain/occurrence_resolver.dart';
import 'p2_home_state.dart';

/// Countdown copy. "19:59 后上课" read like a clock time (7:59 pm), so the
/// short form spells units out: "19 分 59 秒后上课" (R12 detail audit).
String? p2CountdownText(Duration remaining, {bool ending = false}) {
  if (remaining <= Duration.zero) return null;
  final seconds = (remaining.inMilliseconds / 1000).ceil();
  final suffix = ending ? '后下课' : '后上课';
  if (seconds > 3600) {
    var hours = seconds ~/ 3600;
    var minutes = ((seconds % 3600) / 60).ceil();
    if (minutes == 60) {
      hours += 1;
      minutes = 0;
    }
    return minutes == 0 ? '$hours 小时$suffix' : '$hours 小时 $minutes 分$suffix';
  }
  if (!ending && remaining >= const Duration(minutes: 20)) {
    return '${(seconds / 60).ceil()} 分钟$suffix';
  }
  final m = seconds ~/ 60, sec = seconds % 60;
  if (m == 0) return '$sec 秒$suffix';
  return '$m 分 ${sec.toString().padLeft(2, '0')} 秒$suffix';
}

/// A deadline timer rebuilds only this label, never the blurred home background.
class P2CourseCountdown extends StatefulWidget {
  const P2CourseCountdown({
    super.key,
    required this.item,
    required this.now,
    required this.current,
  });
  final ResolvedOccurrence item;
  final DateTime Function() now;
  final bool current;
  @override
  State<P2CourseCountdown> createState() => _CountdownState();
}

class _CountdownState extends State<P2CourseCountdown> {
  Timer? _timer;
  bool _enabled = false;
  String? _text;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _enabled = TickerMode.valuesOf(context).enabled;
    _refresh();
  }

  @override
  void didUpdateWidget(P2CourseCountdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    _refresh();
  }

  void _refresh() {
    _timer?.cancel();
    final remaining =
        (widget.current
                ? p2OccurrenceEnd(widget.item)
                : p2OccurrenceStart(widget.item))
            .difference(widget.now());
    _text = widget.current && remaining > const Duration(minutes: 10)
        ? null
        : p2CountdownText(remaining, ending: widget.current);
    if (!_enabled || remaining <= Duration.zero) return;
    Duration delay;
    if (widget.current && remaining > const Duration(minutes: 10)) {
      delay = remaining - const Duration(minutes: 10);
    } else {
      // R12f: the >1 h form shows minutes ("2 小时 13 分"), so it must tick
      // every minute too (it used to refresh hourly: up to 59 min stale).
      final unit = !widget.current && remaining > const Duration(hours: 1)
          ? 60000
          : !widget.current && remaining >= const Duration(minutes: 20)
          ? 60000
          : 1000;
      final remainder = remaining.inMilliseconds % unit;
      delay = Duration(milliseconds: (remainder == 0 ? unit : remainder) + 5);
      // Enter finer precision at the threshold even if the current bucket is unchanged.
      final threshold = !widget.current && remaining > const Duration(hours: 1)
          ? remaining - const Duration(hours: 1)
          : !widget.current && remaining >= const Duration(minutes: 20)
          ? remaining -
                const Duration(minutes: 20) +
                const Duration(milliseconds: 5)
          : null;
      if (threshold != null && threshold < delay) delay = threshold;
    }
    _timer = Timer(delay, () {
      if (!mounted) return;
      setState(_refresh);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _text == null
      ? const SizedBox.shrink()
      : Text(
          _text!,
          key: const Key('home-course-countdown'),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.primary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        );
}
