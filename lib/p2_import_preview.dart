import 'package:flutter/material.dart';

import 'importing/import_review_data.dart';
import 'p2_palette.dart';
import 'p2_import_surface.dart';
import 'p2_visual.dart';

class P2ImportTimetablePreview extends StatefulWidget {
  const P2ImportTimetablePreview({
    super.key,
    required this.data,
    this.onRowTap,
    this.expanded = false,
    this.initialWeek,
  });
  final ImportPreviewData data;
  final ValueChanged<int>? onRowTap;
  final bool expanded;
  final int? initialWeek;
  @override
  State<P2ImportTimetablePreview> createState() => _TimetablePreviewState();
}

class _TimetablePreviewState extends State<P2ImportTimetablePreview> {
  int timePage = 0;
  late int week = widget.initialWeek ?? widget.data.initialWeek;
  late List<ImportPreviewEntry> events = widget.data.forWeek(week);
  @override
  void didUpdateWidget(covariant P2ImportTimetablePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.data, widget.data)) {
      if (!widget.data.options.contains(week)) week = widget.data.initialWeek;
      events = widget.data.forWeek(week);
    }
  }

  void selectWeek(int next) => setState(() {
    week = next;
    timePage = 0;
    events = widget.data.forWeek(week);
  });

  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final index = widget.data.options.indexOf(week);
    final buckets = <String, List<ImportPreviewEntry>>{};
    for (final event in events) {
      buckets.putIfAbsent(event.label, () => []).add(event);
    }
    final sorted = buckets.entries.toList()
      ..sort((a, b) => a.value.first.sort.compareTo(b.value.first.sort));
    final page = timePage.clamp(
      0,
      sorted.isEmpty ? 0 : (sorted.length - 1) ~/ 24,
    );
    final visible = widget.expanded
        ? sorted.skip(page * 24).take(24).toList()
        : sorted.take(4).toList();
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final minimumWidth = !widget.expanded && textScale <= 1.3
        ? 0.0
        : 440.0 * textScale.clamp(1, 1.8);
    final table = LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth < minimumWidth
            ? minimumWidth
            : constraints.maxWidth;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            child: Table(
              columnWidths: {
                0: FixedColumnWidth(
                  !widget.expanded && textScale <= 1.3 ? 48 : 72,
                ),
              },
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        '时段',
                        style: TextStyle(fontSize: 11, color: palette.muted),
                      ),
                    ),
                    for (final day in ['一', '二', '三', '四', '五', '六', '日'])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          '周$day',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                for (final bucket in visible)
                  TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 7),
                        child: Text(
                          bucket.key.replaceAll('–', '\n'),
                          style: TextStyle(
                            fontSize: 10,
                            height: 1.4,
                            color: palette.muted,
                          ),
                        ),
                      ),
                      for (var day = 1; day <= 7; day++)
                        _cell(
                          context,
                          bucket.value.where((e) => e.day == day).toList(),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
    return P2ImportSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: P2ImportSectionTitle(number: '01', title: '课表预览'),
              ),
              if (!widget.expanded)
                TextButton(
                  onPressed: () async {
                    final row = await Navigator.push<int>(
                      context,
                      MaterialPageRoute(
                        builder: (ctx) => P2BrandedScaffold(
                          title: '周课表预览',
                          onBack: () => Navigator.maybePop(ctx),
                          body: ListView(
                            padding: const EdgeInsets.fromLTRB(
                              18,
                              p2BackToolbarExtent + 8,
                              18,
                              24,
                            ),
                            children: [
                              P2ImportTimetablePreview(
                                data: widget.data,
                                expanded: true,
                                initialWeek: week,
                                onRowTap: (i) => Navigator.pop(ctx, i),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                    if (row != null && mounted) widget.onRowTap?.call(row);
                  },
                  child: const Text('展开查看'),
                ),
            ],
          ),
          Row(
            children: [
              IconButton(
                tooltip: '预览上一周',
                onPressed: index > 0
                    ? () => selectWeek(widget.data.options[index - 1])
                    : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  widget.data.weekLabel(week),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: palette.muted),
                ),
              ),
              IconButton(
                tooltip: '预览下一周',
                onPressed: index >= 0 && index < widget.data.options.length - 1
                    ? () => selectWeek(widget.data.options[index + 1])
                    : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          table,
          if (widget.expanded && sorted.length > 24)
            Row(
              children: [
                IconButton(
                  tooltip: '上一组时段',
                  onPressed: page > 0
                      ? () => setState(() => timePage = page - 1)
                      : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: Text(
                    '${page * 24 + 1}–${((page + 1) * 24).clamp(0, sorted.length)} / ${sorted.length}个时段',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                IconButton(
                  tooltip: '下一组时段',
                  onPressed: (page + 1) * 24 < sorted.length
                      ? () => setState(() => timePage = page + 1)
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
          if (textScale > 1.3)
            Text(
              '可左右滑动查看一周',
              style: TextStyle(fontSize: 11, color: palette.muted),
            ),
          if (events.isEmpty)
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('这一周没有已定位的课程', textAlign: TextAlign.center),
            ),
          if (!widget.expanded && sorted.length > visible.length)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '另有 ${sorted.length - visible.length} 个时段，可展开查看',
                style: TextStyle(fontSize: 11, color: palette.muted),
              ),
            ),
          if (widget.data.term == null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                widget.data.dateMonday != null &&
                        widget.data.entries.every((e) => e.date != null)
                    ? '按文件中的实际日期预览，校历映射仍需确认。'
                    : '按文件中的星期、节次或钟点预览，校历与作息可在下方补充。',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.5,
                  color: palette.muted,
                ),
              ),
            ),
          if (widget.data.unplaced.isNotEmpty)
            TextButton.icon(
              onPressed: widget.onRowTap == null
                  ? null
                  : () => widget.onRowTap!(widget.data.unplaced.first.index),
              icon: const Icon(Icons.info_outline_rounded, size: 17),
              label: Text('${widget.data.unplaced.length} 条安排尚不能定位，点击核对'),
            ),
        ],
      ),
    );
  }

  Widget _cell(BuildContext context, List<ImportPreviewEntry> entries) {
    final palette = P2Palette.of(context);
    if (entries.isEmpty) {
      return Container(
        height: 54,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: palette.inset,
          borderRadius: BorderRadius.circular(9),
        ),
      );
    }
    final first = entries.first;
    final error = entries.any((e) => e.problem);
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Material(
        color: error
            ? Theme.of(context).colorScheme.errorContainer
            : palette.selected,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          key: ValueKey('import-preview-row-${first.index}'),
          borderRadius: BorderRadius.circular(9),
          onTap: widget.onRowTap == null || first.index < 0
              ? null
              : () => widget.onRowTap!(first.index),
          child: Semantics(
            button: widget.onRowTap != null && first.index >= 0,
            label:
                '${first.name}，周${first.day}，${first.label}${error ? '，待核对' : ''}${entries.length > 1 ? '，同时另有${entries.length - 1}条安排' : ''}',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    first.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      color: error
                          ? Theme.of(context).colorScheme.onErrorContainer
                          : palette.primary,
                    ),
                  ),
                  if (entries.length > 1)
                    Text(
                      '+${entries.length - 1}',
                      style: TextStyle(fontSize: 10, color: palette.primary),
                    ),
                  if (error)
                    Icon(
                      Icons.error_outline_rounded,
                      size: 13,
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
