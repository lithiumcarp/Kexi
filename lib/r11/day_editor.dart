import '../p2_live_bottom_sheet.dart';
import '../r12/ink.dart';

import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/calendar.dart';
import '../domain/models.dart';
import '../domain/occurrence_resolver.dart';
import '../domain/schedule_editing.dart';
import '../data/sqlite_schedule_repository.dart' show StaleScheduleRevision;
import '../p2_forms.dart' show p2Weekdays;
import '../p2_palette.dart';
import '../p2_setup.dart' show showP2Error;
import '../p2_store.dart';
import 'r11_tokens.dart';
import 'r11_widgets.dart';
import 'subjects_page.dart';

/// Edit scope for a recurring meeting.
enum EditScope { series, single }

/// Immutable editor state; undo/redo store whole states (cheap: lists share
/// unchanged objects). Nothing is written until "完成/保存".
@immutable
class EditorDraft {
  const EditorDraft(this.courses, this.rules, this.changes);
  final List<Course> courses;
  final List<MeetingRule> rules;
  final List<OccurrenceChange> changes;
}

/// Pure editing operations, unit-testable without widgets. Identity rules:
/// series edits change the MeetingRule (same rule ID, existing single changes
/// keep ruleId/originalDate); single edits put an OccurrenceChange keyed by the
/// original rule instance, so a cross-day move keeps its source identity.
class DayEditorOps {
  const DayEditorOps._();
  static const step = 5, minDuration = 15;

  static int snap(int minute) => (minute / step).round() * step;

  static ScheduleSnapshot snapshotOf(ScheduleSnapshot base, EditorDraft d) =>
      ScheduleSnapshot(
        term: base.term,
        periods: base.periods,
        courses: d.courses,
        rules: d.rules,
        changes: d.changes,
        additions: base.additions,
        revision: base.revision,
      );

  /// Moves/resizes one resolved occurrence. Returns null when the change is
  /// not representable (an error message is then thrown as StateError).
  static EditorDraft retime(
    ScheduleSnapshot base,
    EditorDraft d,
    ResolvedOccurrence o, {
    required EditScope scope,
    required int start,
    required int end,
    int dayShift = 0,
  }) {
    if (start < 0 || end > 1440 || end - start < minDuration) {
      throw StateError('时间需在 00:00–24:00 内，且至少 $minDuration 分钟');
    }
    final ruleId = o.ruleId;
    if (ruleId == null) throw StateError('单次补课请在课程详情中修改');
    final rule = d.rules.singleWhere((r) => r.id == ruleId);
    if (scope == EditScope.series) {
      final weekday = ((rule.weekday - 1 + dayShift) % 7 + 7) % 7 + 1;
      if (weekday != rule.weekday && d.changes.any((c) => c.ruleId == ruleId)) {
        throw StateError('这个时段已有单次调课或停课；请先改“仅本周”或处理这些变动，再整体换到其他星期。');
      }
      // A time that exactly matches a school period stays slot-based so the
      // legacy period grid keeps placing it; anything else is free time.
      final slot = base.periods
          .where((p) => p.startMinute == start && p.endMinute == end)
          .firstOrNull;
      final next = slot != null
          ? rule.copyWith(
              weekday: weekday,
              slotId: slot.id,
              clearExplicitTime: true,
            )
          : rule.copyWith(
              weekday: weekday,
              startMinute: start,
              endMinute: end,
              clearSlot: true,
            );
      return EditorDraft(d.courses, [
        for (final r in d.rules) r.id == ruleId ? next : r,
      ], d.changes);
    }
    final originDate = o.originalDate!;
    final actual = o.actualDate.addDays(dayShift);
    final latest = d.changes
        .where((c) => c.originId == o.originId)
        .fold<int>(0, (m, c) => math.max(m, c.revision));
    final change = OccurrenceChange.replace(
      ruleId: ruleId,
      originalDate: originDate,
      revision: latest + 1,
      actualDate: actual == originDate ? null : actual,
      startMinute: start,
      endMinute: end,
      teacherOverride: _existing(d, o.originId)?.teacherOverride,
      roomOverride: _existing(d, o.originId)?.roomOverride,
    );
    return EditorDraft(d.courses, d.rules, [
      for (final c in d.changes)
        if (c.originId != o.originId) c,
      change,
    ]);
  }

  static OccurrenceChange? _existing(EditorDraft d, String originId) {
    OccurrenceChange? best;
    for (final c in d.changes.where((c) => c.originId == originId)) {
      if (best == null || c.revision > best.revision) best = c;
    }
    return best;
  }

  static EditorDraft addMeeting(
    EditorDraft d, {
    required String id,
    required String courseId,
    required int weekday,
    required int start,
    required int end,
    required WeekPattern weeks,
  }) => EditorDraft(d.courses, [
    ...d.rules,
    MeetingRule(
      id: id,
      courseId: courseId,
      weekday: weekday,
      startMinute: start,
      endMinute: end,
      weeks: weeks,
    ),
  ], d.changes);

  /// Copy = new rule ID, same course, same weeks; placed right after.
  static EditorDraft duplicate(
    ScheduleSnapshot base,
    EditorDraft d,
    String ruleId,
    String newId,
  ) {
    final rule = d.rules.singleWhere((r) => r.id == ruleId);
    final periods = {for (final p in base.periods) p.id: p};
    final t = rule.timeWith(periods)!;
    var start = t.endMinute + 10;
    var end = start + t.durationMinutes;
    if (end > 1440) {
      end = t.startMinute - 10;
      start = end - t.durationMinutes;
    }
    if (start < 0) throw StateError('当天放不下复制的时段');
    return EditorDraft(d.courses, [
      ...d.rules,
      MeetingRule(
        id: newId,
        courseId: rule.courseId,
        weekday: rule.weekday,
        startMinute: start,
        endMinute: end,
        weeks: rule.weeks,
        teacherOverride: rule.teacherOverride,
        roomOverride: rule.roomOverride,
      ),
    ], d.changes);
  }

  static EditorDraft setWeeksChecked(
    TeachingTerm term,
    EditorDraft d,
    String ruleId,
    WeekPattern weeks,
  ) {
    if (weeks.endWeek > term.totalWeeks ||
        weeks.weeksThrough(term.totalWeeks).isEmpty) {
      throw StateError('周次需在第 1–${term.totalWeeks} 周之内');
    }
    final bad = d.changes.where(
      (c) =>
          c.ruleId == ruleId &&
          !weeks.contains(term.weekOf(c.originalDate) ?? -1),
    );
    if (bad.isNotEmpty) {
      throw StateError('新的周次会让已有的单次调课失去原课程，请先处理这些变动。');
    }
    return EditorDraft(d.courses, [
      for (final r in d.rules) r.id == ruleId ? r.copyWith(weeks: weeks) : r,
    ], d.changes);
  }

  /// Series: removes the rule and its single changes. Single: cancels only
  /// this week's instance.
  static EditorDraft remove(
    EditorDraft d,
    ResolvedOccurrence o,
    EditScope scope,
  ) {
    final ruleId = o.ruleId!;
    if (scope == EditScope.series) {
      return EditorDraft(
        d.courses,
        d.rules.where((r) => r.id != ruleId).toList(),
        d.changes.where((c) => c.ruleId != ruleId).toList(),
      );
    }
    final latest = d.changes
        .where((c) => c.originId == o.originId)
        .fold<int>(0, (m, c) => math.max(m, c.revision));
    return EditorDraft(d.courses, d.rules, [
      for (final c in d.changes)
        if (c.originId != o.originId) c,
      OccurrenceChange.cancel(
        ruleId: ruleId,
        originalDate: o.originalDate!,
        revision: latest + 1,
      ),
    ]);
  }

  /// Lays overlapping blocks side by side: returns (column, columns) per item.
  static Map<String, (int, int)> lanes(List<ResolvedOccurrence> day) {
    final sorted = [...day]
      ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
    final result = <String, (int, int)>{};
    var cluster = <ResolvedOccurrence>[];
    var clusterEnd = -1;
    void flush() {
      final laneEnds = <int>[];
      final lane = <String, int>{};
      for (final o in cluster) {
        var i = laneEnds.indexWhere((e) => e <= o.startMinute);
        if (i < 0) {
          laneEnds.add(o.endMinute);
          i = laneEnds.length - 1;
        } else {
          laneEnds[i] = o.endMinute;
        }
        lane[o.originId] = i;
      }
      for (final o in cluster) {
        result[o.originId] = (lane[o.originId]!, laneEnds.length);
      }
      cluster = [];
    }

    for (final o in sorted) {
      if (o.startMinute >= clusterEnd && cluster.isNotEmpty) flush();
      cluster.add(o);
      clusterEnd = math.max(clusterEnd, o.endMinute);
    }
    if (cluster.isNotEmpty) flush();
    return result;
  }
}

/// 排课编辑: one-day large timeline for precise phone editing.
class R11DayEditorPage extends StatefulWidget {
  const R11DayEditorPage({
    super.key,
    required this.store,
    required this.now,
    this.initialWeek,
    this.initialWeekday,
  });
  final P2Store store;
  final DateTime Function() now;

  /// Opens on the week/day the user was looking at (R12 audit #11).
  final int? initialWeek, initialWeekday;
  @override
  State<R11DayEditorPage> createState() => _R11DayEditorPageState();
}

class _R11DayEditorPageState extends State<R11DayEditorPage> {
  static const _pxPerMinute = 1.1;
  late ScheduleSnapshot _base;
  late EditorDraft _draft;
  final _undo = <EditorDraft>[];
  final _redo = <EditorDraft>[];
  late int _week;
  late int _weekday;
  EditScope _scope = EditScope.series;
  String? _selected; // originId
  String? _subject; // course id for "放进时间轴"
  bool _saving = false;
  // Live gesture preview: (originId, start, end, dayShift)
  (String, int, int, int)? _preview;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _base = widget.store.snapshot!;
    _draft = EditorDraft(_base.courses, _base.rules, _base.changes);
    final n = widget.now();
    final today = CalendarDate(n.year, n.month, n.day);
    _week = (_base.term!.weekOf(today) ?? 1).clamp(1, _base.term!.totalWeeks);
    _weekday = _base.term!.weekOf(today) == null ? 1 : today.weekday;
    if (widget.initialWeek != null) {
      _week = widget.initialWeek!.clamp(1, _base.term!.totalWeeks);
    }
    if (widget.initialWeekday != null) {
      _weekday = widget.initialWeekday!.clamp(1, 7);
    }
    _subject = _base.courses.firstOrNull?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo((7 * 60) * _pxPerMinute);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool get _dirty =>
      !identical(_draft.rules, _base.rules) ||
      !identical(_draft.courses, _base.courses) ||
      !identical(_draft.changes, _base.changes);

  ScheduleSnapshot get _snapshot => DayEditorOps.snapshotOf(_base, _draft);

  CalendarDate get _date =>
      _base.term!.mondayOfWeek(_week).addDays(_weekday - 1);

  void _commit(EditorDraft Function() op) {
    try {
      final next = op();
      // Validate structure now; conflicts are allowed (shown, not blocked).
      DayEditorOps.snapshotOf(_base, next).validate();
      setState(() {
        _undo.add(_draft);
        _redo.clear();
        _draft = next;
      });
      HapticFeedback.selectionClick();
    } catch (error) {
      showP2Error(context, error);
    }
  }

  void _undoStep() {
    if (_undo.isEmpty) return;
    setState(() {
      _redo.add(_draft);
      _draft = _undo.removeLast();
    });
  }

  void _redoStep() {
    if (_redo.isEmpty) return;
    setState(() {
      _undo.add(_draft);
      _draft = _redo.removeLast();
    });
  }

  Future<void> _save() async {
    if (_saving || !_dirty) return;
    setState(() => _saving = true);
    try {
      await widget.store.apply((current) {
        if (current.revision != _base.revision) {
          throw StaleScheduleRevision(_base.revision, current.revision);
        }
        return ScheduleEditing.applyEditorDraft(
          current,
          courses: _draft.courses,
          rules: _draft.rules,
          changes: _draft.changes,
        );
      });
      widget.store.announceSaved(message: '排课已保存');
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      // The view keeps the unsaved draft; nothing was written on failure.
      if (mounted) showP2Error(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('有未保存的排课改动'),
        content: const Text('离开前要保存吗？放弃后课表保持编辑前的样子。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, 'stay'),
            child: const Text('继续编辑'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, 'discard'),
            child: const Text('放弃改动'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, 'save'),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (choice == 'save') {
      await _save();
      return false; // _save pops on success
    }
    return choice == 'discard';
  }

  String _newId(String p) => widget.store.newId(p);

  int _firstGap(List<ResolvedOccurrence> day, int length) {
    var start = 8 * 60;
    final sorted = [...day]
      ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
    for (final o in sorted) {
      if (start + length <= o.startMinute) break;
      start = math.max(start, DayEditorOps.snap(o.endMinute + 10));
    }
    return math.min(start, 1440 - length);
  }

  void _addSubject(List<ResolvedOccurrence> day) {
    final courseId = _subject;
    if (courseId == null) {
      showP2Error(context, StateError('请先在科目库新建科目'));
      return;
    }
    const length = 95;
    final start = _firstGap(day, length);
    final id = _newId('rule');
    _commit(
      () => DayEditorOps.addMeeting(
        _draft,
        id: id,
        courseId: courseId,
        weekday: _weekday,
        start: start,
        end: start + length,
        weeks: WeekPattern.range(1, _base.term!.totalWeeks),
      ),
    );
    _selected = null;
  }

  Future<void> _editWeeks(MeetingRule rule) async {
    final total = _base.term!.totalWeeks;
    final pattern = await showP2LiveBottomSheet<WeekPattern>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _WeeksSheet(rule: rule, totalWeeks: total),
    );
    if (pattern == null) return;
    _commit(
      () => DayEditorOps.setWeeksChecked(_base.term!, _draft, rule.id, pattern),
    );
  }

  Future<void> _editTime(ResolvedOccurrence o) async {
    final result = await showP2LiveBottomSheet<(int, int)>(
      context: context,
      showDragHandle: true,
      builder: (_) => _TimeSheet(start: o.startMinute, end: o.endMinute),
    );
    if (result == null) return;
    _commit(
      () => DayEditorOps.retime(
        _base,
        _draft,
        o,
        scope: _scope,
        start: result.$1,
        end: result.$2,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final term = _base.term!;
    final resolver = OccurrenceResolver(_snapshot);
    final weekItems = resolver.forTeachingWeek(_week);
    final day = weekItems.where((o) => o.actualDate == _date).toList();
    final conflictIds = <String>{};
    for (final c in resolver.conflictSamples()) {
      if (c.actualDate == _date) {
        conflictIds
          ..add(c.first.originId)
          ..add(c.second.originId);
      }
    }
    final selected = day.where((o) => o.originId == _selected).firstOrNull;
    final courses = {for (final c in _draft.courses) c.id: c};
    final h = R11Tokens.horizontal(context);
    return PopScope(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _saving) return;
        if (await _confirmLeave() && context.mounted) {
          Navigator.pop(context, false);
        }
      },
      child: Scaffold(
        backgroundColor: palette.background,
        appBar: AppBar(
          backgroundColor: palette.background,
          surfaceTintColor: Colors.transparent,
          title: const Text(
            '排课编辑',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: R11Pill(
                key: const Key('editor-save'),
                label: _saving ? '保存中' : (_dirty ? '完成' : '无改动'),
                primary: true,
                onPressed: _dirty && !_saving ? _save : null,
              ),
            ),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: h),
              child: Row(
                children: [
                  _WeekButton(
                    week: _week,
                    total: term.totalWeeks,
                    onChanged: (w) => setState(() {
                      _week = w;
                      _selected = null;
                    }),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: '上一周',
                    onPressed: _week > 1 ? () => setState(() => _week--) : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  IconButton(
                    tooltip: '下一周',
                    onPressed: _week < term.totalWeeks
                        ? () => setState(() => _week++)
                        : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: h - 4),
              child: Row(
                children: [
                  for (var d = 1; d <= 7; d++)
                    Expanded(
                      child: _DayChip(
                        key: Key('editor-day-$d'),
                        label: p2Weekdays[d - 1],
                        date: term.mondayOfWeek(_week).addDays(d - 1).day,
                        count: weekItems
                            .where((o) => o.actualDate.weekday == d)
                            .length,
                        selected: d == _weekday,
                        onTap: () => setState(() {
                          _weekday = d;
                          _selected = null;
                        }),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              key: const Key('editor-subjects'),
              height: 74,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: h),
                children: [
                  for (final c in _draft.courses)
                    _SubjectChip(
                      course: c,
                      selected: c.id == _subject,
                      onTap: () => setState(() => _subject = c.id),
                    ),
                  _SubjectChip.add(
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => R11SubjectsPage(store: widget.store),
                        ),
                      );
                      if (!mounted) return;
                      // Subjects are saved immediately; adopt new ones without losing the draft.
                      final latest = widget.store.snapshot!;
                      setState(() {
                        final known = _draft.courses.map((c) => c.id).toSet();
                        final added = latest.courses
                            .where((c) => !known.contains(c.id))
                            .toList();
                        final updated = {
                          for (final c in latest.courses) c.id: c,
                        };
                        if (latest.revision != _base.revision && !_dirty) {
                          _base = latest;
                          _draft = EditorDraft(
                            latest.courses,
                            latest.rules,
                            latest.changes,
                          );
                        } else if (added.isNotEmpty || updated.isNotEmpty) {
                          // Keep undo history consistent: catalog changes are already persisted.
                          _base = ScheduleSnapshot(
                            term: latest.term,
                            periods: latest.periods,
                            courses: latest.courses,
                            rules: _base.rules,
                            changes: _base.changes,
                            additions: latest.additions,
                            revision: latest.revision,
                          );
                          _draft = EditorDraft(
                            [
                              for (final c in _draft.courses)
                                updated[c.id] ?? c,
                              ...added,
                            ],
                            _draft.rules,
                            _draft.changes,
                          );
                        }
                        _subject ??= _draft.courses.firstOrNull?.id;
                      });
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: h),
              child: Wrap(
                key: const Key('editor-actions'),
                spacing: 8,
                runSpacing: 8,
                children: [
                  R11Pill(
                    key: const Key('editor-add'),
                    label: '添加',
                    icon: Icons.add_rounded,
                    onPressed: () => _addSubject(day),
                  ),
                  R11Pill(
                    key: const Key('editor-copy'),
                    label: '复制',
                    icon: Icons.copy_rounded,
                    onPressed: selected?.ruleId == null
                        ? null
                        : () => _commit(
                            () => DayEditorOps.duplicate(
                              _base,
                              _draft,
                              selected!.ruleId!,
                              _newId('rule'),
                            ),
                          ),
                  ),
                  R11Pill(
                    key: const Key('editor-undo'),
                    label: '撤销',
                    icon: Icons.undo_rounded,
                    onPressed: _undo.isEmpty ? null : _undoStep,
                  ),
                  R11Pill(
                    key: const Key('editor-redo'),
                    label: '重做',
                    icon: Icons.redo_rounded,
                    onPressed: _redo.isEmpty ? null : _redoStep,
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(h, 10, h, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${p2Weekdays[_weekday - 1]} · ${day.length} 节${conflictIds.isEmpty ? '' : ' · ${conflictIds.length} 节时间重叠'}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: conflictIds.isEmpty
                            ? palette.ink
                            : palette.danger,
                      ),
                    ),
                  ),
                  SegmentedButton<EditScope>(
                    key: const Key('editor-scope'),
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: const [
                      ButtonSegment(
                        value: EditScope.series,
                        label: Text('整个系列'),
                      ),
                      ButtonSegment(
                        value: EditScope.single,
                        label: Text('仅本周'),
                      ),
                    ],
                    selected: {_scope},
                    onSelectionChanged: (v) =>
                        setState(() => _scope = v.single),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: h),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(R11Tokens.radiusCard),
                    border: Border.all(color: palette.line, width: .8),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(R11Tokens.radiusCard),
                    child: LayoutBuilder(
                      builder: (context, c) => SingleChildScrollView(
                        key: const Key('editor-timeline'),
                        controller: _scroll,
                        child: SizedBox(
                          height: 1440 * _pxPerMinute,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              for (var hour = 0; hour < 24; hour++)
                                Positioned(
                                  top: hour * 60 * _pxPerMinute,
                                  left: 0,
                                  right: 0,
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 52,
                                        child: Padding(
                                          padding: const EdgeInsets.only(
                                            left: 10,
                                            top: 2,
                                          ),
                                          child: Text(
                                            '${hour.toString().padLeft(2, '0')}:00',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: palette.muted,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Container(
                                          height: .8,
                                          color: palette.line,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              Positioned.fill(
                                left: 56,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.translucent,
                                  onTap: () => setState(() => _selected = null),
                                ),
                              ),
                              ..._blocks(
                                context,
                                day,
                                courses,
                                conflictIds,
                                c.maxWidth - 60,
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
            AnimatedSize(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: R11Tokens.overlayMs),
              curve: Curves.easeOutCubic,
              child: selected == null
                  ? Padding(
                      padding: EdgeInsets.fromLTRB(
                        h,
                        8,
                        h,
                        12 + MediaQuery.paddingOf(context).bottom,
                      ),
                      child: Text(
                        '点选课程后：长按拖动换时间或左右拖到其他天；拖上下圆点调整时长。',
                        style: TextStyle(fontSize: 12, color: palette.muted),
                      ),
                    )
                  : _SelectionBar(
                      key: ValueKey(selected.originId),
                      occurrence: selected,
                      rule: _draft.rules
                          .where((r) => r.id == selected.ruleId)
                          .firstOrNull,
                      totalWeeks: term.totalWeeks,
                      scope: _scope,
                      onTime: () => _editTime(selected),
                      onWeeks: (rule) => _editWeeks(rule),
                      onDelete: selected.ruleId == null
                          ? null
                          : () {
                              _commit(
                                () => DayEditorOps.remove(
                                  _draft,
                                  selected,
                                  _scope,
                                ),
                              );
                              setState(() => _selected = null);
                            },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _blocks(
    BuildContext context,
    List<ResolvedOccurrence> day,
    Map<String, Course> courses,
    Set<String> conflictIds,
    double width,
  ) {
    final palette = P2Palette.of(context);
    final lanes = DayEditorOps.lanes(day);
    return [
      for (final o in day)
        () {
          final (lane, laneCount) = lanes[o.originId] ?? (0, 1);
          final preview = _preview?.$1 == o.originId ? _preview : null;
          final start = preview?.$2 ?? o.startMinute;
          final end = preview?.$3 ?? o.endMinute;
          final shift = preview?.$4 ?? 0;
          final laneWidth = width / laneCount;
          final course = courses[o.courseId];
          final color = Color(o.colorValue ?? 0xFF6275AF);
          final isSelected = _selected == o.originId;
          return Positioned(
            key: ValueKey('block-${o.originId}'),
            top: start * _pxPerMinute,
            height: math.max(28, (end - start) * _pxPerMinute),
            left: 56 + lane * laneWidth + 2,
            width: laneWidth - 4,
            child: _Block(
              occurrence: o,
              course: course,
              color: color,
              selected: isSelected,
              conflict: conflictIds.contains(o.originId),
              start: start,
              end: end,
              dayShift: shift,
              editable: o.ruleId != null,
              onTap: () => setState(() => _selected = o.originId),
              onMove: (dy, dx) {
                final delta = DayEditorOps.snap((dy / _pxPerMinute).round());
                final len = o.endMinute - o.startMinute;
                final s = (o.startMinute + delta).clamp(0, 1440 - len);
                final dayShift = (dx / 72).truncate().clamp(
                  1 - _weekday,
                  7 - _weekday,
                );
                setState(() {
                  _selected = o.originId;
                  _preview = (o.originId, s, s + len, dayShift);
                });
              },
              onResize: (dy, top) {
                final delta = DayEditorOps.snap((dy / _pxPerMinute).round());
                var s = o.startMinute, e = o.endMinute;
                if (top) {
                  s = (s + delta).clamp(0, e - DayEditorOps.minDuration);
                } else {
                  e = (e + delta).clamp(s + DayEditorOps.minDuration, 1440);
                }
                setState(() => _preview = (o.originId, s, e, 0));
              },
              onEnd: () {
                final p = _preview;
                setState(() => _preview = null);
                if (p == null ||
                    (p.$2 == o.startMinute && p.$3 == o.endMinute && p.$4 == 0)) {
                  return;
                }
                _commit(
                  () => DayEditorOps.retime(
                    _base,
                    _draft,
                    o,
                    scope: _scope,
                    start: p.$2,
                    end: p.$3,
                    dayShift: p.$4,
                  ),
                );
                if (p.$4 != 0) {
                  setState(() {
                    _weekday += p.$4;
                    _selected = _scope == EditScope.series ? null : o.originId;
                  });
                }
              },
              onCancel: () => setState(() => _preview = null),
              ink: palette.ink,
              muted: palette.muted,
              danger: palette.danger,
            ),
          );
        }(),
    ];
  }
}

class _Block extends StatefulWidget {
  const _Block({
    required this.occurrence,
    required this.course,
    required this.color,
    required this.selected,
    required this.conflict,
    required this.start,
    required this.end,
    required this.dayShift,
    required this.editable,
    required this.onTap,
    required this.onMove,
    required this.onResize,
    required this.onEnd,
    required this.onCancel,
    required this.ink,
    required this.muted,
    required this.danger,
  });
  final ResolvedOccurrence occurrence;
  final Course? course;
  final Color color, ink, muted, danger;
  final bool selected, conflict, editable;
  final int start, end, dayShift;
  final VoidCallback onTap, onEnd, onCancel;
  final void Function(double dy, double dx) onMove;
  final void Function(double dy, bool top) onResize;

  @override
  State<_Block> createState() => _BlockState();
}

/// Holds the gesture origin across rebuilds (the parent rebuilds on every
/// preview frame, which replaces gesture callbacks).
class _BlockState extends State<_Block> {
  Offset? origin;

  /// Picked up by a long press: the block lifts (scale + shadow) so it reads
  /// as "in hand" while it follows the finger (R12 editor interaction).
  bool lifted = false;
  void _lift(bool on) {
    if (lifted == on) return;
    setState(() => lifted = on);
    if (on) HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final occurrence = w.occurrence, course = w.course, color = w.color;
    final selected = w.selected, conflict = w.conflict, editable = w.editable;
    final start = w.start, end = w.end, dayShift = w.dayShift;
    final ink = w.ink, muted = w.muted, danger = w.danger;
    final onTap = w.onTap, onEnd = w.onEnd, onCancel = w.onCancel;
    final onMove = w.onMove, onResize = w.onResize;
    final label =
        '${occurrence.title} ${formatClock(start)}–${formatClock(end)}${dayShift == 0 ? '' : ' → ${p2Weekdays[(occurrence.actualDate.weekday - 1 + dayShift) % 7]}'}';
    Widget handle(bool top) => Positioned(
      left: 0,
      right: 0,
      top: top ? -14 : null,
      bottom: top ? null : -14,
      height: 30,
      child: GestureDetector(
        key: Key('block-handle-${top ? 'top' : 'bottom'}'),
        behavior: HitTestBehavior.opaque,
        // Measure from the finger-down point so the slop is not lost.
        dragStartBehavior: DragStartBehavior.down,
        onVerticalDragStart: (d) => origin = d.globalPosition,
        onVerticalDragUpdate: (d) {
          final o = origin;
          if (o != null) onResize(d.globalPosition.dy - o.dy, top);
        },
        onVerticalDragEnd: (_) {
          origin = null;
          onEnd();
        },
        onVerticalDragCancel: () {
          origin = null;
          onCancel();
        },
        child: Center(
          child: Container(
            width: 30,
            height: 8,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: color, width: 1.4),
            ),
          ),
        ),
      ),
    );
    return Semantics(
      label: label,
      selected: selected,
      button: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: GestureDetector(
              key: Key('block-body-${occurrence.originId}'),
              onTap: onTap,
              onLongPressStart: editable
                  ? (d) {
                      origin = d.globalPosition;
                      _lift(true);
                    }
                  : null,
              onLongPressMoveUpdate: editable
                  ? (d) {
                      final o = origin;
                      if (o != null) {
                        onMove(
                          d.globalPosition.dy - o.dy,
                          d.globalPosition.dx - o.dx,
                        );
                      }
                    }
                  : null,
              onLongPressEnd: editable
                  ? (_) {
                      origin = null;
                      _lift(false);
                      onEnd();
                    }
                  : null,
              onLongPressCancel: editable
                  ? () {
                      origin = null;
                      _lift(false);
                      onCancel();
                    }
                  : null,
              child: AnimatedScale(
                scale: lifted ? 1.035 : 1,
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: lifted ? Curves.easeOutBack : Curves.easeOutCubic,
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: R11Tokens.pressMs),
                  padding: const EdgeInsets.fromLTRB(10, 5, 6, 4),
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(
                      color.withValues(alpha: selected || lifted ? .28 : .17),
                      Theme.of(context).colorScheme.surface,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    // Uniform border only: rounded boxes cannot paint mixed sides.
                    border: Border.all(
                      color: conflict
                          ? danger
                          : (selected ? color : color.withValues(alpha: .22)),
                      width: 1.2,
                    ),
                    boxShadow: lifted
                        ? [
                            BoxShadow(
                              color: color.withValues(alpha: .35),
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ]
                        : const [],
                  ),
                  child: ClipRect(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              R11SubjectIcons.of(
                                course?.iconKey,
                                course?.fullName ?? occurrence.title,
                              ),
                              size: 13,
                              color: r12Ink(
                                color,
                                Color.alphaBlend(
                                  color.withValues(alpha: .28),
                                  Theme.of(context).colorScheme.surface,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                course?.shortName ?? occurrence.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                            ),
                            if (conflict)
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 14,
                                color: danger,
                              ),
                          ],
                        ),
                        Text(
                          '${formatClock(start)}–${formatClock(end)}${dayShift == 0 ? '' : ' → ${p2Weekdays[(occurrence.actualDate.weekday - 1 + dayShift) % 7]}'}${occurrence.room == null ? '' : ' · ${occurrence.room}'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (selected && editable) ...[handle(true), handle(false)],
        ],
      ),
    );
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    super.key,
    required this.occurrence,
    required this.rule,
    required this.totalWeeks,
    required this.scope,
    required this.onTime,
    required this.onWeeks,
    required this.onDelete,
  });
  final ResolvedOccurrence occurrence;
  final MeetingRule? rule;
  final int totalWeeks;
  final EditScope scope;
  final VoidCallback onTime;
  final void Function(MeetingRule) onWeeks;
  final VoidCallback? onDelete;
  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final weeks =
        rule?.weeks.weeksThrough(totalWeeks).toList() ?? const <int>[];
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(top: BorderSide(color: palette.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${occurrence.title} · ${formatClock(occurrence.startMinute)}–${formatClock(occurrence.endMinute)}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
          const SizedBox(height: 2),
          Text(
            rule == null
                ? '单次补课 · 请在课程详情中修改'
                : '${describeWeeks(rule!.weeks, totalWeeks)}（${weeks.length} 周）· ${scope == EditScope.series ? '改动作用于整个系列' : '改动仅作用于本周'}',
            style: TextStyle(fontSize: 12, color: palette.muted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              R11Pill(
                key: const Key('editor-time'),
                label: '精确时间',
                icon: Icons.schedule_rounded,
                onPressed: rule == null ? null : onTime,
              ),
              R11Pill(
                key: const Key('editor-weeks'),
                label: '周次',
                icon: Icons.date_range_rounded,
                onPressed: rule == null ? null : () => onWeeks(rule!),
              ),
              R11Pill(
                key: const Key('editor-delete'),
                label: scope == EditScope.series ? '删除时段' : '本周停课',
                icon: Icons.delete_outline_rounded,
                onPressed: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String describeWeeks(WeekPattern w, int total) => switch (w.kind) {
  WeekPatternKind.range =>
    w.startWeek == 1 && w.endWeek == total
        ? '全学期'
        : '第 ${w.startWeek}–${w.endWeek} 周',
  WeekPatternKind.odd => '第 ${w.startWeek}–${w.endWeek} 周单周',
  WeekPatternKind.even => '第 ${w.startWeek}–${w.endWeek} 周双周',
  WeekPatternKind.custom => '第 ${w.customWeeks.join('、')} 周',
};

class _WeeksSheet extends StatefulWidget {
  const _WeeksSheet({required this.rule, required this.totalWeeks});
  final MeetingRule rule;
  final int totalWeeks;
  @override
  State<_WeeksSheet> createState() => _WeeksSheetState();
}

class _WeeksSheetState extends State<_WeeksSheet> {
  late Set<int> _weeks = widget.rule.weeks
      .weeksThrough(widget.totalWeeks)
      .toSet();
  void _preset(bool Function(int) keep) => setState(
    () => _weeks = {
      for (var w = 1; w <= widget.totalWeeks; w++)
        if (keep(w)) w,
    },
  );

  WeekPattern? get _pattern {
    if (_weeks.isEmpty) return null;
    final sorted = _weeks.toList()..sort();
    final a = sorted.first, b = sorted.last;
    final contiguous = sorted.length == b - a + 1;
    if (contiguous) return WeekPattern.range(a, b);
    bool every(bool Function(int) f) =>
        sorted.length ==
            [
              for (var w = a; w <= b; w++)
                if (f(w)) w,
            ].length &&
        sorted.every(f);
    if (every((w) => w.isOdd) && a.isOdd) return WeekPattern.odd(a, b);
    if (every((w) => w.isEven) && a.isEven) return WeekPattern.even(a, b);
    return WeekPattern.custom(_weeks);
  }

  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '上课周次',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  label: const Text('全学期'),
                  onPressed: () => _preset((_) => true),
                ),
                ActionChip(
                  label: const Text('单周'),
                  onPressed: () => _preset((w) => w.isOdd),
                ),
                ActionChip(
                  label: const Text('双周'),
                  onPressed: () => _preset((w) => w.isEven),
                ),
                ActionChip(
                  label: const Text('清空'),
                  onPressed: () => setState(() => _weeks = {}),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var w = 1; w <= widget.totalWeeks; w++)
                  SizedBox(
                    width: 44,
                    height: 40,
                    child: FilterChip(
                      key: Key('week-$w'),
                      showCheckmark: false,
                      padding: EdgeInsets.zero,
                      labelPadding: EdgeInsets.zero,
                      label: Center(child: Text('$w')),
                      selected: _weeks.contains(w),
                      onSelected: (v) =>
                          setState(() => v ? _weeks.add(w) : _weeks.remove(w)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              _pattern == null
                  ? '至少选择一周'
                  : describeWeeks(_pattern!, widget.totalWeeks),
              style: TextStyle(color: palette.muted, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            R11Pill(
              key: const Key('weeks-confirm'),
              label: '确定',
              primary: true,
              onPressed: _pattern == null
                  ? null
                  : () => Navigator.pop(context, _pattern),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeSheet extends StatefulWidget {
  const _TimeSheet({required this.start, required this.end});
  final int start, end;
  @override
  State<_TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<_TimeSheet> {
  late int _start = widget.start, _end = widget.end;
  Widget _stepper(String label, int value, ValueChanged<int> set) => Row(
    children: [
      SizedBox(width: 44, child: Text(label)),
      IconButton(
        onPressed: () => set(value - 5),
        icon: const Icon(Icons.remove_rounded),
      ),
      Expanded(
        child: Center(
          child: Text(
            formatClock(value),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
      IconButton(
        onPressed: () => set(value + 5),
        icon: const Icon(Icons.add_rounded),
      ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final valid =
        _start >= 0 &&
        _end <= 1440 &&
        _end - _start >= DayEditorOps.minDuration;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '精确时间',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            _stepper(
              '开始',
              _start,
              (v) => setState(
                () => _start = v.clamp(0, 1440 - DayEditorOps.minDuration),
              ),
            ),
            _stepper(
              '结束',
              _end,
              (v) => setState(
                () => _end = v.clamp(DayEditorOps.minDuration, 1440),
              ),
            ),
            Text(
              '时长 ${_end - _start} 分钟 · 步长 5 分钟',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            R11Pill(
              key: const Key('time-confirm'),
              label: '确定',
              primary: true,
              onPressed: valid
                  ? () => Navigator.pop(context, (_start, _end))
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _WeekButton extends StatelessWidget {
  const _WeekButton({
    required this.week,
    required this.total,
    required this.onChanged,
  });
  final int week, total;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => PopupMenuButton<int>(
    key: const Key('editor-week'),
    initialValue: week,
    onSelected: onChanged,
    itemBuilder: (_) => [
      for (var w = 1; w <= total; w++)
        PopupMenuItem(value: w, child: Text('第 $w 周')),
    ],
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: P2Palette.of(context).surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: P2Palette.of(context).line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.calendar_today_outlined, size: 16),
          const SizedBox(width: 6),
          Text(
            '第 $week 周',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const Icon(Icons.expand_more_rounded, size: 18),
        ],
      ),
    ),
  );
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    super.key,
    required this.label,
    required this.date,
    required this.count,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final int date, count;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '$label $date 日，$count 节课',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? palette.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? palette.line : Colors.transparent,
            ),
          ),
          child: Column(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  color: selected ? palette.ink : palette.muted,
                ),
              ),
              Text(
                '$date',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: palette.ink,
                ),
              ),
              SizedBox(
                height: 6,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < math.min(count, 3); i++)
                      Container(
                        width: 4,
                        height: 4,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          color: palette.navSelected,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubjectChip extends StatelessWidget {
  const _SubjectChip({
    required Course this.course,
    required this.selected,
    required this.onTap,
  });
  const _SubjectChip.add({required this.onTap})
    : course = null,
      selected = false;
  final Course? course;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final color = course == null
        ? palette.muted
        : Color(course!.colorValue ?? 0xFF6275AF);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          key: Key(
            course == null
                ? 'editor-subject-library'
                : 'editor-subject-${course!.id}',
          ),
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            width: 72,
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected
                    ? r12Ink(color, palette.surface, minContrast: 3)
                    : palette.line,
                width: selected ? 1.6 : .8,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: r12Ink(
                      color,
                      palette.surface,
                      minContrast: 3,
                    ).withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    course == null
                        ? Icons.add_rounded
                        : R11SubjectIcons.of(course!.iconKey, course!.fullName),
                    size: 18,
                    color: r12Ink(color, palette.surface),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  course == null
                      ? '科目库'
                      : (course!.shortName ?? course!.fullName),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
