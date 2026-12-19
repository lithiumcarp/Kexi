import 'p2_palette.dart';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart'
    show
        CupertinoPicker,
        CupertinoTheme,
        CupertinoThemeData,
        CupertinoTextThemeData;

import 'domain/calendar.dart';
import 'p2_motion.dart';

class P2DateField extends StatefulWidget {
  const P2DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.onlyMondays = false,
  });

  final String label;
  final CalendarDate? value;
  final ValueChanged<CalendarDate> onChanged;
  final bool onlyMondays;

  @override
  State<P2DateField> createState() => _P2DateFieldState();
}

class _P2DateFieldState extends State<P2DateField> {
  bool _open = false;
  late DateTime _month;
  int _direction = 1;

  @override
  void initState() {
    super.initState();
    final value = widget.value;
    final now = DateTime.now();
    _month = DateTime(value?.year ?? now.year, value?.month ?? now.month);
  }

  @override
  Widget build(BuildContext context) {
    final month = _month;
    final firstWeekday = DateTime(_month.year, _month.month).weekday;
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final cellCount = ((firstWeekday - 1 + days + 6) ~/ 7) * 7;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 7),
        _FieldSurface(
          key: Key('p2-field-${widget.label}'),
          open: _open,
          header: OutlinedButton.icon(
            key: Key('${widget.label}-button'),
            onPressed: () => setState(() => _open = !_open),
            icon: const Icon(Icons.calendar_month_rounded, size: 19),
            label: Text(widget.value?.iso ?? '选择日期'),
          ),
          panel: P2Reveal(
            open: _open,
            child: _open
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                IconButton(
                                  tooltip: '上个月',
                                  onPressed: () => setState(() {
                                    _direction = -1;
                                    _month = DateTime(
                                      _month.year,
                                      _month.month - 1,
                                    );
                                  }),
                                  icon: const Icon(Icons.chevron_left_rounded),
                                ),
                                Expanded(
                                  child: P2ContentTransition(
                                    identity: _month,
                                    direction: _direction,
                                    child: Text(
                                      '${_month.year} 年 ${_month.month} 月',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: '下个月',
                                  onPressed: () => setState(() {
                                    _direction = 1;
                                    _month = DateTime(
                                      _month.year,
                                      _month.month + 1,
                                    );
                                  }),
                                  icon: const Icon(Icons.chevron_right_rounded),
                                ),
                              ],
                            ),
                            P2ContentTransition(
                              identity: _month,
                              direction: _direction,
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      for (final label in [
                                        '一',
                                        '二',
                                        '三',
                                        '四',
                                        '五',
                                        '六',
                                        '日',
                                      ])
                                        Expanded(
                                          child: Center(child: Text(label)),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  for (var row = 0; row < cellCount ~/ 7; row++)
                                    Row(
                                      children: [
                                        for (
                                          var column = 0;
                                          column < 7;
                                          column++
                                        )
                                          Expanded(
                                            child: Builder(
                                              builder: (context) {
                                                final day =
                                                    row * 7 +
                                                    column -
                                                    firstWeekday +
                                                    2;
                                                if (day < 1 || day > days) {
                                                  return const SizedBox(
                                                    height: 42,
                                                  );
                                                }
                                                final date = CalendarDate(
                                                  month.year,
                                                  month.month,
                                                  day,
                                                );
                                                final enabled =
                                                    !widget.onlyMondays ||
                                                    column == 0;
                                                final selected =
                                                    widget.value == date;
                                                return TextButton(
                                                  key: Key('date-${date.iso}'),
                                                  onPressed: enabled
                                                      ? () {
                                                          widget.onChanged(
                                                            date,
                                                          );
                                                          setState(
                                                            () => _open = false,
                                                          );
                                                        }
                                                      : null,
                                                  style: TextButton.styleFrom(
                                                    padding: EdgeInsets.zero,
                                                    backgroundColor: selected
                                                        ? Theme.of(context)
                                                              .colorScheme
                                                              .primaryContainer
                                                        : null,
                                                  ),
                                                  child: Text('$day'),
                                                );
                                              },
                                            ),
                                          ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ),
      ],
    );
  }
}

class P2ClockField extends StatefulWidget {
  const P2ClockField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.allowEndOfDay = false,
  });

  final String label;
  final int? value;
  final ValueChanged<int> onChanged;
  final bool allowEndOfDay;

  @override
  State<P2ClockField> createState() => _P2ClockFieldState();
}

class _P2ClockFieldState extends State<P2ClockField> {
  bool _open = false;
  Future<void> _pick() async {
    if (_open) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _open = true);
    try {
      final minute = await showP2Dialog<int>(
        context: context,
        builder: (context) => Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      widget.label,
                      style: Theme.of(context).textTheme.titleMedium!
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _ClockWheel(
                    label: widget.label,
                    initialMinute: (widget.value ?? 0).clamp(0, 1440),
                    allowEndOfDay: widget.allowEndOfDay || widget.value == 1440,
                    onCancel: () => Navigator.pop(context),
                    onConfirm: (value) => Navigator.pop(context, value),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      if (mounted && minute != null) widget.onChanged(minute);
    } finally {
      if (mounted) setState(() => _open = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(widget.label, style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: 7),
      _FieldSurface(
        key: Key('p2-field-${widget.label}'),
        open: _open,
        header: OutlinedButton.icon(
          key: Key('${widget.label}-button'),
          onPressed: _pick,
          icon: const Icon(Icons.schedule_rounded, size: 19),
          label: Text(
            widget.value == null ? '选择时间' : formatClock(widget.value!),
          ),
        ),
        panel: const SizedBox(width: double.infinity),
      ),
    ],
  );
}

/// Draft-only wheel state. Confirmation reads the currently centered items,
/// even during a fling. A new session always starts from the committed value.
class _ClockWheel extends StatefulWidget {
  const _ClockWheel({
    required this.label,
    required this.initialMinute,
    required this.allowEndOfDay,
    required this.onCancel,
    required this.onConfirm,
  });
  final String label;
  final int initialMinute;
  final bool allowEndOfDay;
  final VoidCallback onCancel;
  final ValueChanged<int> onConfirm;
  @override
  State<_ClockWheel> createState() => _ClockWheelState();
}

class _ClockWheelState extends State<_ClockWheel> {
  late bool _endOfDay = widget.initialMinute == 1440;
  late final _hours = FixedExtentScrollController(
    initialItem: widget.initialMinute ~/ 60,
  );
  late final _minutes = FixedExtentScrollController(
    initialItem: widget.initialMinute % 60,
  );
  bool _closing = false;
  void _finish(bool confirm) {
    if (_closing) return;
    _closing = true;
    if (confirm) {
      widget.onConfirm(
        _hours.selectedItem == 24
            ? 1440
            : _hours.selectedItem * 60 + _minutes.selectedItem,
      );
    } else {
      widget.onCancel();
    }
  }

  @override
  void dispose() {
    _hours.dispose();
    _minutes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final extent = (MediaQuery.textScalerOf(context).scale(20) * 1.5).clamp(
      46.0,
      120.0,
    );
    Widget wheel(
      String unit,
      int count,
      FixedExtentScrollController controller,
      Key key,
    ) => Expanded(
      child: Column(
        children: [
          Text(unit, style: theme.textTheme.labelMedium),
          const SizedBox(height: 8),
          SizedBox(
            height: extent * 3.5,
            child: Semantics(
              label: _endOfDay && controller == _minutes ? '分钟固定为00' : unit,
              child: IgnorePointer(
                ignoring: _endOfDay && controller == _minutes,
                child: ExcludeSemantics(
                  excluding: _endOfDay && controller == _minutes,
                  child: Opacity(
                    opacity: _endOfDay && controller == _minutes ? .45 : 1,
                    child: CupertinoPicker(
                      key: key,
                      scrollController: controller,
                      itemExtent: extent,
                      diameterRatio: 1.6,
                      squeeze: 1.1,
                      selectionOverlay: DecoratedBox(
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(
                            alpha: .08,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onSelectedItemChanged: (item) {
                        if (controller == _hours && widget.allowEndOfDay) {
                          final end = item == 24;
                          if (end && _minutes.hasClients) {
                            _minutes.jumpToItem(0);
                          }
                          if (end != _endOfDay) setState(() => _endOfDay = end);
                        }
                      },
                      children: [
                        for (var i = 0; i < count; i++)
                          Center(child: Text(i.toString().padLeft(2, '0'))),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return CupertinoTheme(
      data: CupertinoThemeData(
        brightness: theme.brightness,
        primaryColor: theme.colorScheme.primary,
        textTheme: CupertinoTextThemeData(
          pickerTextStyle: TextStyle(
            fontSize: 20,
            color: theme.colorScheme.onSurface,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              wheel(
                '小时',
                widget.allowEndOfDay ? 25 : 24,
                _hours,
                Key('clock-hour-${widget.label}'),
              ),
              const SizedBox(width: 16),
              wheel('分钟', 60, _minutes, Key('clock-minute-${widget.label}')),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _endOfDay ? '24:00 表示当天结束' : '滑动选择 · 24小时制',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 12,
            runSpacing: 8,
            children: [
              TextButton(
                key: Key('clock-cancel-${widget.label}'),
                onPressed: () => _finish(false),
                child: const Text('取消'),
              ),
              FilledButton(
                key: Key('clock-confirm-${widget.label}'),
                onPressed: () => _finish(true),
                child: const Text('确定'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FieldSurface extends StatelessWidget {
  const _FieldSurface({
    super.key,
    required this.open,
    required this.header,
    required this.panel,
  });
  final bool open;
  final Widget header;
  final Widget panel;
  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : P2Motion.panel,
      curve: P2Motion.arrival,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: P2Palette.of(context).inset.withValues(alpha: .92),
        borderRadius: BorderRadius.circular(open ? 15 : 11),
        border: Border.all(color: P2Palette.of(context).line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Theme(
            data: Theme.of(context).copyWith(
              outlinedButtonTheme: OutlinedButtonThemeData(
                style: OutlinedButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  side: BorderSide.none,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
              ),
              cardTheme: const CardThemeData(
                color: Colors.transparent,
                elevation: 0,
                margin: EdgeInsets.zero,
              ),
            ),
            child: header,
          ),
          Theme(
            data: Theme.of(context).copyWith(
              cardTheme: const CardThemeData(
                color: Colors.transparent,
                elevation: 0,
                margin: EdgeInsets.zero,
              ),
            ),
            child: panel,
          ),
        ],
      ),
    );
  }
}
