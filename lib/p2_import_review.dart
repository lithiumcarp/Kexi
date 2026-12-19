part of 'p2_smart_import.dart';

extension _ImportReview on _SmartImportState {
  Widget review(BuildContext context) {
    if (document != null && committedId == null) return groupedReview(context);
    final doc = document, archive = document?.backup;
    final header = <Widget>[
      const P2PageIntro(eyebrow: 'IMPORT · 智能导入', title: '导入课表'),
      const SizedBox(height: 18),
      P2ImportSection(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              key: const Key('csv-pick'),
              onPressed: busy ? null : () => pick(),
              icon: const Icon(Icons.upload_file_rounded),
              label: Text(busy ? (committing ? '正在保存…' : '正在识别…') : '选择课表文件'),
            ),
            const SizedBox(height: 8),
            const Text(
              'CSV · XLSX · ICS · 课汐完整备份',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, height: 1.6),
            ),
            if (request != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  '${request!.name}${doc == null ? '' : ' · ${archive == null ? doc.format.toUpperCase() : '课汐完整备份'}'}',
                  style: const TextStyle(fontSize: 12, height: 1.6),
                ),
              ),
            if (busy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
              if (committedId == null && !committing)
                TextButton(
                  onPressed: cancelRecognition,
                  child: const Text('取消识别'),
                ),
            ],
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                TextButton.icon(
                  key: const Key('csv-template'),
                  onPressed: busy
                      ? null
                      : () async {
                          try {
                            await widget.files.saveTemplate(CsvImport.template);
                          } catch (e) {
                            if (mounted) changed(() => error = explain(e));
                          }
                        },
                  icon: const Icon(Icons.download_rounded, size: 17),
                  label: const Text('示例模板'),
                ),
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  P2ImportHistoryPage(store: widget.store),
                            ),
                          );
                          if (mounted) await returnedFromHistory();
                        },
                  icon: const Icon(Icons.history_rounded, size: 17),
                  label: const Text('导入记录'),
                ),
              ],
            ),
          ],
        ),
      ),
      if (error != null) ...[
        const SizedBox(height: 14),
        P2ImportSection(
          child: Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    height: 1.6,
                  ),
                ),
                if (widget.store.snapshot!.revision != revision ||
                    widget.store.activeTimetableId != targetId)
                  TextButton(
                    onPressed: () => changed(adoptTarget),
                    child: const Text('刷新并重新核对'),
                  ),
              ],
            ),
          ),
        ),
      ],
      if (message != null) ...[
        const SizedBox(height: 14),
        P2ImportSection(
          child: Semantics(
            liveRegion: true,
            child: Text(message!, style: const TextStyle(height: 1.6)),
          ),
        ),
      ],
      if (committedId != null) ...[
        const SizedBox(height: 14),
        FilledButton(onPressed: leave, child: const Text('完成 · 查看课表')),
        TextButton(onPressed: busy ? null : undo, child: const Text('撤销本次导入')),
      ],
      if (doc == null && drafts.isNotEmpty) ...[
        const SizedBox(height: 18),
        P2ImportSection(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '继续上次的导入',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              for (final draft in drafts.take(8))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    (draft['request'] as Map?)?['name']?.toString() ?? '导入草稿',
                  ),
                  subtitle: Text(
                    '草稿 · ${DateTime.fromMillisecondsSinceEpoch(draft['updatedMs'] as int).toLocal().toString().substring(0, 16)}',
                  ),
                  onTap: busy ? null : () => resume(draft),
                  trailing: IconButton(
                    tooltip: '删除草稿',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: busy
                        ? null
                        : () async {
                            try {
                              await widget.store.deleteImportDraft(
                                draft['id'] as String,
                              );
                              await loadSupport();
                            } catch (e) {
                              if (mounted) changed(() => error = explain(e));
                            }
                          },
                  ),
                ),
            ],
          ),
        ),
      ],
    ];
    return PopScope(
      canPop: !busy && allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !busy) leave();
      },
      child: P2BrandedScaffold(
        title: '导入课表',
        onBack: leave,
        body: ListView.builder(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(
            18,
            p2BackToolbarExtent + 8,
            18,
            36,
          ),
          itemCount: header.length,
          itemBuilder: (context, i) => header[i],
        ),
      ),
    );
  }

  Widget rowCard(int index) {
    final row = rows[index],
        c = rows[index].course,
        planned = plan?.rows[index];
    final issues = planned?.issues ?? row.issues;
    final clock = row.startMinute == null
        ? (c.periods.isEmpty
              ? '时间待补充'
              : RegExp(r'^\d+(?:[-–~]\d+)?$').hasMatch(c.periods)
              ? '第${c.periods}节'
              : c.periods)
        : '${formatClock(row.startMinute!)}–${row.endMinute == null ? '待补充' : formatClock(row.endMinute!)}';
    return P2ImportSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CheckboxListTile(
            key: Key('csv-include-$index'),
            contentPadding: EdgeInsets.zero,
            value: row.included,
            onChanged: busy
                ? null
                : (v) => changed(
                    () => rows[index] = row.copyWith(included: v == true),
                  ),
            title: Text(
              '${reviewDayLabel(row)} · $clock',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              '${c.weeks.isEmpty ? (row.date == null ? '教学周待补充' : '指定日期') : '${c.weeks}周'}\n${[c.teacher, c.room].where((s) => s.isNotEmpty).join(' · ')}',
              style: const TextStyle(height: 1.7),
            ),
          ),
          if (planned?.duplicate ?? false)
            const Text('重复安排 · 不再新增', style: TextStyle(fontSize: 12)),
          if (issues.isNotEmpty)
            Text(
              issues.join('\n'),
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
                height: 1.6,
              ),
            ),
          if (planned?.canUpdate ?? false)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('更新这条已有安排'),
              subtitle: Text(planned?.previousDescription ?? '保留未涉及的课程与单次变动'),
              value: updates.contains(index),
              onChanged: (v) => changed(() {
                if (v == true) {
                  updates.add(index);
                } else {
                  updates.remove(index);
                }
              }),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: Key('csv-edit-$index'),
              onPressed: busy ? null : () => edit(index),
              icon: const Icon(Icons.edit_outlined, size: 17),
              label: const Text('修改'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ImportWeekPreview extends StatefulWidget {
  const _ImportWeekPreview({required this.snapshot});
  final ScheduleSnapshot snapshot;
  @override
  State<_ImportWeekPreview> createState() => _WeekPreviewState();
}

class _WeekPreviewState extends State<_ImportWeekPreview> {
  late int week = () {
    final all = OccurrenceResolver(widget.snapshot).allOccurrences();
    return (all.isEmpty
            ? 1
            : widget.snapshot.term!.weekOf(all.first.actualDate) ?? 1)
        .clamp(1, widget.snapshot.term!.totalWeeks);
  }();
  @override
  Widget build(BuildContext context) {
    final events = OccurrenceResolver(widget.snapshot).forTeachingWeek(week);
    return P2BrandedScaffold(
      title: '周课表预览',
      onBack: () => Navigator.maybePop(context),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 36),
        children: [
          Row(
            children: [
              IconButton(
                tooltip: '上一周',
                onPressed: week > 1 ? () => setState(() => week--) : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  '第 $week / ${widget.snapshot.term!.totalWeeks} 教学周',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: '下一周',
                onPressed: week < widget.snapshot.term!.totalWeeks
                    ? () => setState(() => week++)
                    : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          for (var day = 1; day <= 7; day++)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: P2ImportSection(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '周${['一', '二', '三', '四', '五', '六', '日'][day - 1]} · ${widget.snapshot.term!.mondayOfWeek(week).addDays(day - 1).iso}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    if (!events.any((e) => e.actualDate.weekday == day))
                      const Text('没有课程', style: TextStyle(fontSize: 12)),
                    for (final event in events.where(
                      (e) => e.actualDate.weekday == day,
                    ))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(event.title),
                        subtitle: Text(
                          '${formatClock(event.startMinute)}–${formatClock(event.endMinute)} · ${event.room ?? '地点未填写'}',
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
