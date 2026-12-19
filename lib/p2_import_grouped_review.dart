part of 'p2_smart_import.dart';

extension _GroupedImportReview on _SmartImportState {
  static const rowsPerPage = 12;

  String reviewDayLabel(SmartImportRow row) {
    if (row.date != null) return row.date!.iso;
    try {
      return '周${['一', '二', '三', '四', '五', '六', '日'][CsvImport.weekday(row.course.weekday) - 1]}';
    } on FormatException {
      return row.course.weekday.isEmpty ? '星期待核对' : row.course.weekday;
    }
  }

  void refreshReview() {
    reviewIssues = List.generate(
      rows.length,
      (i) => List<String>.of(plan?.rows[i].issues ?? rows[i].issues),
    );
    reviewGroups = ImportCourseGroup.collect(rows, reviewIssues);
    for (final group in reviewGroups) {
      expandedGroups.putIfAbsent(group.id, () => group.hasProblems);
    }
    final archive = document?.backup;
    if (archive != null) {
      if (!identical(reviewPreview.archive, archive)) {
        reviewPreview = ImportPreviewData.fromArchive(archive);
      }
    } else {
      reviewPreview = ImportPreviewData.fromRows(
        rows,
        term: term,
        periods: periods,
        issues: reviewIssues,
      );
    }
  }

  List<int> get problemRows => [
    for (var i = 0; i < rows.length; i++)
      if (rows[i].included && reviewIssues[i].isNotEmpty) i,
  ];
  bool get timesMissing {
    if (!needsTimes) return false;
    if (periods.isEmpty) return true;
    for (final row in rows.where(
      (r) =>
          r.included &&
          (r.startMinute == null || r.endMinute == null) &&
          r.issues.isEmpty,
    )) {
      try {
        CsvImport.periods(row.course.periods, periods);
      } on FormatException {
        return true;
      }
    }
    return false;
  }

  bool get consentMissing =>
      (plan?.reusedCourses.isNotEmpty ?? false) && !reuseAcknowledged;
  int get remainingRequirements => document?.backup != null
      ? 0
      : (term == null ? 1 : 0) +
            (timesMissing ? 1 : 0) +
            problemRows.length +
            (consentMissing ? 1 : 0);

  Future<void> focusRow(int index) async {
    if (!mounted || index < 0 || index >= rows.length) return;
    final group = reviewGroups.firstWhere((g) => g.indices.contains(index));
    updateView(() {
      expandedGroups[group.id] = true;
      groupPages[group.id] = group.indices.indexOf(index) ~/ rowsPerPage;
    });
    await focusReviewKey(rowKeys.putIfAbsent(index, GlobalKey.new));
  }

  Future<void> focusReviewKey(GlobalKey key) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !scroll.hasClients) return;
    if (key.currentContext == null) {
      // Only runs on explicit navigation. Lazy sections need to be brought
      // into the viewport before ensureVisible has a render object to target.
      scroll.jumpTo(0);
      await WidgetsBinding.instance.endOfFrame;
      for (
        var i = 0;
        i < 160 && mounted && scroll.hasClients && key.currentContext == null;
        i++
      ) {
        final position = scroll.position;
        final next = (position.pixels + position.viewportDimension * .8).clamp(
          0.0,
          position.maxScrollExtent,
        );
        if (next == position.pixels) break;
        scroll.jumpTo(next);
        await WidgetsBinding.instance.endOfFrame;
      }
    }
    final target = key.currentContext;
    if (target != null && target.mounted) {
      await Scrollable.ensureVisible(
        target,
        alignment: .12,
        duration: MediaQuery.disableAnimationsOf(target)
            ? Duration.zero
            : const Duration(milliseconds: 280),
        curve: P2Motion.arrival,
      );
    }
  }

  void focusNextRequirement() {
    if (term == null) {
      jump(calendarKey);
    } else if (timesMissing) {
      jump(timesKey);
    } else if (problemRows.isNotEmpty) {
      unawaited(focusRow(problemRows.first));
    } else if (consentMissing) {
      jump(consentKey);
    } else if (newTable && name.text.trim().isEmpty) {
      jump(targetKey);
    } else {
      updateView(() => message = '所选安排已存在，或没有可新增的课程安排。');
    }
  }

  Future<void> openImportHistory() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => P2ImportHistoryPage(store: widget.store),
      ),
    );
    if (mounted) await returnedFromHistory();
  }

  Widget groupedReview(BuildContext context) {
    final doc = document!,
        archive = document!.backup,
        palette = P2Palette.of(context);
    final problems = problemRows;
    final missing = remainingRequirements;
    Widget archiveSection(String number, String title, List<Widget> content) =>
        P2ImportSection(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              P2ImportSectionTitle(
                number: number,
                title: title,
                status: '备份已提供',
              ),
              const SizedBox(height: 14),
              ...content,
            ],
          ),
        );
    final header = <Widget>[
      Row(
        children: [
          Expanded(
            child: Text(
              request?.name ?? doc.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: palette.muted),
            ),
          ),
          TextButton.icon(
            key: const Key('csv-pick'),
            onPressed: busy ? null : () => pick(),
            icon: const Icon(Icons.swap_horiz_rounded, size: 17),
            label: const Text('更换文件'),
          ),
          IconButton(
            tooltip: '导入记录',
            onPressed: busy ? null : openImportHistory,
            icon: const Icon(Icons.history_rounded, size: 21),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              archive == null
                  ? '已识别${reviewGroups.where((g) => !g.id.startsWith('未命名#')).length}门课程 · ${rows.length}条安排'
                  : '已识别为课汐完整备份',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
            if (archive != null)
              Text(
                '${archive.courses.length}门课程 · ${archive.rules.length}条节次安排 · ${archive.changes.length + archive.additions.length}条单次变动',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: palette.muted,
                ),
              )
            else
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                children: [
                  Text(
                    '已选择${rows.where((r) => r.included).length}条 · 重复${plan?.rows.where((r) => r.duplicate).length ?? 0}条',
                    style: TextStyle(fontSize: 12, color: palette.muted),
                  ),
                  TextButton.icon(
                    key: const Key('import-problem-summary'),
                    onPressed: problems.isEmpty
                        ? null
                        : () => focusRow(problems.first),
                    icon: Icon(
                      problems.isEmpty
                          ? Icons.check_circle_outline_rounded
                          : Icons.error_outline_rounded,
                      size: 16,
                    ),
                    label: Text('待核对${problems.length}条'),
                  ),
                ],
              ),
            if (missing > 0)
              TextButton.icon(
                key: const Key('import-missing-summary'),
                onPressed: focusNextRequirement,
                icon: const Icon(Icons.fact_check_outlined, size: 16),
                label: Text('还需补充内容 · $missing项'),
              )
            else
              Row(
                key: const Key('import-completion-status'),
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 17,
                    color: palette.primary,
                  ),
                  const SizedBox(width: 6),
                  const Text('信息已完整', style: TextStyle(fontSize: 12)),
                ],
              ),
          ],
        ),
      ),
      if (busy) const LinearProgressIndicator(),
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: P2ImportSection(
            child: Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      height: 1.5,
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
        ),
      if (message != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Semantics(
            liveRegion: true,
            child: Text(message!, style: const TextStyle(height: 1.5)),
          ),
        ),
      KeyedSubtree(
        key: const Key('import-inline-preview'),
        child: P2ImportTimetablePreview(
          key: ValueKey(draftId),
          data: reviewPreview,
          onRowTap: archive == null ? focusRow : null,
        ),
      ),
      if (archive == null &&
          doc.headers.isNotEmpty &&
          !doc.format.endsWith('-grid') &&
          (!doc.mapping.containsKey('name') ||
              doc.notes.any((note) => note.contains('候选列'))))
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const Key('import-fix-column-mapping'),
            onPressed: busy ? null : mapping,
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: const Text('核对列对应'),
          ),
        ),
      const SizedBox(height: 24),
      if (archive == null)
        calendarForm()
      else
        archiveSection('02', '校历安排', [
          Text('第一教学周的周一 · ${archive.term?.firstMonday.iso ?? '未提供'}'),
          const SizedBox(height: 8),
          Text('总教学周数 · ${archive.term?.totalWeeks ?? '未提供'}'),
        ]),
      const SizedBox(height: 24),
      if (archive != null)
        archiveSection('03', '作息安排', [
          for (final period in archive.periods)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(period.label),
              trailing: Text(
                '${formatClock(period.startMinute)}–${formatClock(period.endMinute)}',
              ),
            ),
          if (archive.periods.isEmpty) const Text('备份中的课程使用具体起止时间。'),
        ])
      else if (needsTimes)
        timesForm()
      else
        KeyedSubtree(
          key: timesKey,
          child: P2ImportSection(
            key: const Key('import-school-times'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const P2ImportSectionTitle(
                  number: '03',
                  title: '作息安排',
                  status: '文件已提供',
                ),
                const SizedBox(height: 12),
                const Text(
                  '课程已包含具体起止时间，无需补充节次作息。',
                  style: TextStyle(height: 1.6),
                ),
                Text(
                  '可在下方课程中逐条核对或修改时间。',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.6,
                    color: palette.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      const SizedBox(height: 24),
      P2ImportSection(
        key: const Key('import-section-courses'),
        child: P2ImportSectionTitle(
          number: '04',
          title: '已识别课程',
          status: problems.isEmpty
              ? '${archive?.courses.length ?? reviewGroups.length}门'
              : '${problems.length}条待核对',
          warning: problems.isNotEmpty,
        ),
      ),
      const SizedBox(height: 12),
    ];
    final footer = <Widget>[
      if (consentMissing) ...[reuseConsent(), const SizedBox(height: 18)],
      if (doc.notes.isNotEmpty ||
          doc.headers.isNotEmpty ||
          doc.sheetNames.length > 1)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: P2ImportSection(
            child: ExpansionTile(
              key: const Key('import-recognition-options'),
              tilePadding: EdgeInsets.zero,
              title: const Text('识别设置与来源'),
              children: [
                if (doc.notes.isNotEmpty)
                  Text(
                    doc.notes.join('\n'),
                    style: const TextStyle(fontSize: 12, height: 1.6),
                  ),
                if (doc.headers.isNotEmpty)
                  TextButton.icon(
                    onPressed: busy ? null : mapping,
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: const Text('调整识别 · 批量修改列对应'),
                  ),
                if (doc.sheetNames.length > 1)
                  P2DropdownField<int>(
                    initialValue: request!.sheetIndex,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '工作表'),
                    items: [
                      for (var i = 0; i < doc.sheetNames.length; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text(doc.sheetNames[i]),
                        ),
                    ],
                    onChanged: busy
                        ? null
                        : (i) async {
                            if (i != null &&
                                await confirm(
                                      '切换工作表？',
                                      '当前预览将保存为草稿，随后重新识别所选工作表。',
                                    ) ==
                                    true &&
                                mounted) {
                              await saveDraft();
                              await reparse(
                                SmartImportRequest(
                                  name: request!.name,
                                  text: request!.text,
                                  sheetIndex: i,
                                ),
                              );
                            }
                          },
                  ),
              ],
            ),
          ),
        ),
      KeyedSubtree(
        key: targetKey,
        child: P2ImportSection(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '保存到哪里',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              SwitchListTile.adaptive(
                key: const Key('import-new-table'),
                contentPadding: EdgeInsets.zero,
                title: const Text('保存为新课表'),
                subtitle: Text(
                  newTable
                      ? '当前课表保持原样'
                      : '${archive == null ? '追加或确认更新' : '替换恢复'}「${widget.store.activeTimetableName}」',
                ),
                value: newTable,
                onChanged: busy ? null : (v) => changed(() => newTable = v),
              ),
              if (newTable)
                TextField(
                  key: const Key('import-name'),
                  controller: name,
                  maxLength: 24,
                  decoration: const InputDecoration(labelText: '新课表名称'),
                  onChanged: (_) {
                    updateView(() {});
                    saveSoon();
                  },
                ),
            ],
          ),
        ),
      ),
    ];
    final courseCount = archive?.courses.length ?? reviewGroups.length;
    return PopScope(
      canPop: !busy && allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !busy) leave();
      },
      child: P2BrandedScaffold(
        title: '导入课表',
        onBack: leave,
        bottomBar: confirmBar(context),
        body: ListView.builder(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(
            18,
            p2BackToolbarExtent + 8,
            18,
            24,
          ),
          itemCount: header.length + courseCount + footer.length,
          itemBuilder: (context, i) {
            if (i < header.length) return header[i];
            final index = i - header.length;
            if (index >= courseCount) return footer[index - courseCount];
            if (archive == null) return groupCard(reviewGroups[index]);
            final course = archive.courses[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: P2ImportSection(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.menu_book_rounded),
                  title: Text(course.fullName),
                  subtitle: Text(
                    [
                      if (course.teacher?.isNotEmpty == true) course.teacher!,
                      if (course.room?.isNotEmpty == true) course.room!,
                    ].join(' · '),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget reuseConsent() => KeyedSubtree(
    key: consentKey,
    child: P2ImportSection(
      child: CheckboxListTile(
        key: const Key('csv-reuse-confirm'),
        contentPadding: EdgeInsets.zero,
        title: Text('复用${plan!.reusedCourses.length}门已有课程'),
        subtitle: const Text('保留原课程颜色，各条安排分别保存教师与地点。'),
        value: reuseAcknowledged,
        onChanged: (v) => changed(() => reuseAcknowledged = v == true),
      ),
    ),
  );

  Widget confirmBar(BuildContext context) {
    final archive = document?.backup;
    final ready =
        (archive != null || plan?.canCommit == true && !consentMissing) &&
        (!newTable || name.text.trim().isNotEmpty);
    final duplicatesOnly =
        archive == null &&
        plan != null &&
        rows.any((r) => r.included) &&
        plan!.rows
            .where((r) => r.input.included)
            .every((r) => r.duplicate && r.issues.isEmpty);
    final added =
        plan?.rows
            .where((r) => r.input.included && !r.duplicate && r.issues.isEmpty)
            .length ??
        0;
    return Material(
      color: P2Palette.of(context).surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => jump(targetKey),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  newTable
                      ? '新建「${name.text.trim().isEmpty ? '请填写名称' : name.text.trim()}」'
                      : '${archive == null ? '导入到' : '替换恢复'}「${widget.store.activeTimetableName}」',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: P2Palette.of(context).muted,
                  ),
                ),
              ),
            ),
            FilledButton.icon(
              key: const Key('csv-confirm'),
              onPressed: busy || duplicatesOnly
                  ? null
                  : ready
                  ? commit
                  : focusNextRequirement,
              icon: Icon(
                ready ? Icons.check_rounded : Icons.fact_check_outlined,
              ),
              label: Text(
                busy
                    ? '正在保存…'
                    : duplicatesOnly
                    ? '所选安排已存在'
                    : ready
                    ? (archive != null
                          ? '确认${newTable ? '新建并恢复' : '替换并恢复'}'
                          : '确认导入$added条安排')
                    : remainingRequirements > 0
                    ? '继续补充 · $remainingRequirements项待确认'
                    : '核对导入内容',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget groupCard(ImportCourseGroup group) {
    final palette = P2Palette.of(context),
        scheme = Theme.of(context).colorScheme;
    final expanded = expandedGroups[group.id] ?? group.hasProblems;
    final page = (groupPages[group.id] ?? 0).clamp(
      0,
      (group.indices.length - 1) ~/ rowsPerPage,
    );
    return Padding(
      key: groupKeys.putIfAbsent(group.id, GlobalKey.new),
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: group.hasProblems
            ? Color.alphaBlend(
                scheme.errorContainer.withValues(alpha: .28),
                palette.surface,
              )
            : palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(19),
          side: BorderSide(
            color: group.hasProblems
                ? scheme.error.withValues(alpha: .45)
                : palette.line,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: ValueKey('import-group-${group.id}'),
              onTap: () =>
                  updateView(() => expandedGroups[group.id] = !expanded),
              child: Padding(
                padding: const EdgeInsets.all(17),
                child: Row(
                  children: [
                    Icon(
                      group.hasProblems
                          ? Icons.error_outline_rounded
                          : Icons.menu_book_outlined,
                      color: group.hasProblems ? scheme.error : palette.primary,
                      size: 23,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            group.name,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${group.indices.length}条安排 · 已选择${group.indices.where((i) => rows[i].included).length}条',
                            style: TextStyle(
                              fontSize: 12,
                              color: palette.muted,
                            ),
                          ),
                          if (group.hasProblems)
                            Text(
                              '${group.problemIndices.length}条待核对',
                              key: ValueKey('import-group-problem-${group.id}'),
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.7,
                                color: scheme.error,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                    AnimatedRotation(
                      turns: expanded ? .5 : 0,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      curve: P2Motion.arrival,
                      child: const Icon(Icons.expand_more_rounded),
                    ),
                  ],
                ),
              ),
            ),
            if (expanded) ...[
              for (final i
                  in group.indices.skip(page * rowsPerPage).take(rowsPerPage))
                KeyedSubtree(
                  key: rowKeys.putIfAbsent(i, GlobalKey.new),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    child: rowCard(i),
                  ),
                ),
              if (group.indices.length > rowsPerPage)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: '上一组安排',
                        onPressed: page > 0
                            ? () => updateView(
                                () => groupPages[group.id] = page - 1,
                              )
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Expanded(
                        child: Text(
                          '${page * rowsPerPage + 1}–${((page + 1) * rowsPerPage).clamp(0, group.indices.length)} / ${group.indices.length}条',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      IconButton(
                        tooltip: '下一组安排',
                        onPressed:
                            (page + 1) * rowsPerPage < group.indices.length
                            ? () => updateView(
                                () => groupPages[group.id] = page + 1,
                              )
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
