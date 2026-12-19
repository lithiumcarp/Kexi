import 'p2_popup.dart';

import 'package:flutter/material.dart';

import 'domain/calendar.dart';
import 'domain/models.dart';
import 'domain/occurrence_resolver.dart';
import 'domain/schedule_editing.dart';
import 'p2_inputs.dart';
import 'p2_motion.dart';
import 'p2_setup.dart' show showP2Error, p2ErrorMessage;
import 'p2_store.dart';
import 'p2_visual.dart';
import 'p2_course_colors.dart';

const p2Weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
const p2CourseColors = [
  Color(0xFFE6F0FF),
  Color(0xFFE9F6EE),
  Color(0xFFF0EBFF),
  Color(0xFFFFF1E8),
  Color(0xFFE8F5F9),
  Color(0xFFFFEDF2),
  Color(0xFFFFF7D6),
  Color(0xFFDCF2EF),
  Color(0xFFF8E5E2),
  Color(0xFFE9EDF3),
];
const p2CourseColorNames = [
  '雾蓝',
  '浅绿',
  '丁香',
  '暖杏',
  '湖青',
  '樱粉',
  '麦黄',
  '薄荷',
  '珊瑚',
  '暖灰',
];

enum _WeekChoice { all, range, odd, even, custom }

class P2MeetingPage extends StatefulWidget {
  const P2MeetingPage({
    super.key,
    required this.store,
    this.prefillWeekday,
    this.prefillSlotId,
    this.editingRuleId,
  });

  final P2Store store;
  final int? prefillWeekday;
  final String? prefillSlotId;
  final String? editingRuleId;

  @override
  State<P2MeetingPage> createState() => _P2MeetingPageState();
}

class _P2MeetingPageState extends State<P2MeetingPage> {
  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  bool _nameError = false;
  final _defaultTeacher = TextEditingController();
  final _defaultRoom = TextEditingController();
  final _ruleTeacher = TextEditingController();
  final _ruleRoom = TextEditingController();
  final _startWeek = TextEditingController(text: '1');
  final _endWeek = TextEditingController();
  final _customWeeks = TextEditingController();
  late int _weekday;
  String? _slotId;
  // University free time (schema v6). Kept verbatim when editing such a rule.
  bool _explicitTime = false;
  final _startTime = TextEditingController(text: '08:00');
  final _endTime = TextEditingController(text: '09:40');
  String? _courseId;
  bool _newCourse = true;
  _WeekChoice _weekChoice = _WeekChoice.all;
  int _colorIndex = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final schedule = widget.store.snapshot!;
    final rule = widget.editingRuleId == null
        ? null
        : schedule.rules.singleWhere((item) => item.id == widget.editingRuleId);
    _weekday = rule?.weekday ?? widget.prefillWeekday ?? 1;
    _slotId =
        rule?.slotId ??
        widget.prefillSlotId ??
        (schedule.periods.isEmpty ? null : schedule.periods.first.id);
    _explicitTime =
        (rule?.hasExplicitTime ?? false) ||
        (rule == null && schedule.periods.isEmpty);
    if (rule?.hasExplicitTime ?? false) {
      _startTime.text = formatClock(rule!.startMinute!);
      _endTime.text = formatClock(rule.endMinute!);
    }
    _newCourse = rule == null && schedule.courses.isEmpty;
    _courseId =
        rule?.courseId ??
        (schedule.courses.isEmpty ? null : schedule.courses.first.id);
    _endWeek.text = '${schedule.term!.totalWeeks}';
    if (rule != null) {
      _ruleTeacher.text = rule.teacherOverride ?? '';
      _ruleRoom.text = rule.roomOverride ?? '';
      _startWeek.text = '${rule.weeks.startWeek}';
      _endWeek.text = '${rule.weeks.endWeek}';
      _customWeeks.text = rule.weeks.customWeeks.join(', ');
      _weekChoice = switch (rule.weeks.kind) {
        WeekPatternKind.range =>
          rule.weeks.startWeek == 1 &&
                  rule.weeks.endWeek == schedule.term!.totalWeeks
              ? _WeekChoice.all
              : _WeekChoice.range,
        WeekPatternKind.odd => _WeekChoice.odd,
        WeekPatternKind.even => _WeekChoice.even,
        WeekPatternKind.custom => _WeekChoice.custom,
      };
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _defaultTeacher,
      _defaultRoom,
      _ruleTeacher,
      _ruleRoom,
      _startWeek,
      _endWeek,
      _customWeeks,
      _startTime,
      _endTime,
    ]) {
      controller.dispose();
    }
    _nameFocus.dispose();
    super.dispose();
  }

  WeekPattern _pattern(int totalWeeks) {
    final start = int.tryParse(_startWeek.text.trim());
    final end = int.tryParse(_endWeek.text.trim());
    if (_weekChoice == _WeekChoice.range && start != null && end != null) {
      if (start < 1 || end < 1) throw StateError('周次从第 1 周开始');
      if (end < start) throw StateError('结束周不能早于起始周');
      if (end > totalWeeks) throw StateError('本学期只有 $totalWeeks 周');
    }
    return switch (_weekChoice) {
      _WeekChoice.all => WeekPattern.range(1, totalWeeks),
      _WeekChoice.range when start != null && end != null => WeekPattern.range(
        start,
        end,
      ),
      _WeekChoice.odd => WeekPattern.odd(1, totalWeeks),
      _WeekChoice.even => WeekPattern.even(1, totalWeeks),
      _WeekChoice.custom => WeekPattern.custom(
        p2ParseWeekList(_customWeeks.text, totalWeeks),
      ),
      _ => throw StateError('请填写有效的起止教学周'),
    };
  }

  Future<void> _save() async {
    if (_saving) return;
    final schedule = widget.store.snapshot!;
    final newName = _name.text.trim();
    if (_newCourse && newName.isEmpty) {
      setState(() => _nameError = true);
      _nameFocus.requestFocus();
      showP2Error(context, StateError('请填写课程完整名称'));
      return;
    }
    try {
      final course = _newCourse
          ? Course(
              id: widget.store.newId('course'),
              fullName: newName,
              teacher: _emptyToNull(_defaultTeacher.text),
              room: _emptyToNull(_defaultRoom.text),
              colorValue: p2CourseColors[_colorIndex].toARGB32(),
            )
          : null;
      final selectedCourseId = course?.id ?? _courseId;
      if (selectedCourseId == null) throw StateError('请选择已有课程');
      int? start, end;
      if (_explicitTime) {
        start = p2ParseClock(_startTime.text);
        end = p2ParseClock(_endTime.text);
        if (start == null || end == null || end <= start) {
          throw StateError('请填写有效的开始和结束时间（如 08:00–09:40）');
        }
      } else if (_slotId == null) {
        throw StateError('请先设置学校作息，或改用自定义时间');
      }
      final rule = MeetingRule(
        id: widget.editingRuleId ?? widget.store.newId('rule'),
        courseId: selectedCourseId,
        weekday: _weekday,
        slotId: _explicitTime ? null : _slotId,
        startMinute: start,
        endMinute: end,
        weeks: _pattern(schedule.term!.totalWeeks),
        teacherOverride: _emptyToNull(_ruleTeacher.text),
        roomOverride: _emptyToNull(_ruleRoom.text),
      );
      setState(() => _saving = true);
      await widget.store.apply(
        (current) => widget.editingRuleId == null
            ? ScheduleEditing.addMeeting(current, rule: rule, newCourse: course)
            : ScheduleEditing.updateMeeting(current, rule),
      );
      widget.store.announceSaved(message: '已保存上课安排', ruleId: rule.id);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) showP2Error(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showP2Dialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除这条上课安排？'),
        content: const Text('这条安排的所有相关教学周及单次变动都会移除。课程基本信息仍保留，之后可以复用。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('保留'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('删除安排'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.store.apply(
        (current) =>
            ScheduleEditing.removeMeeting(current, widget.editingRuleId!),
      );
      widget.store.announceSaved(message: '已删除上课安排');
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) showP2Error(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final schedule = widget.store.snapshot!;

    final editing = widget.editingRuleId != null;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return P2BrandedScaffold(
      title: editing ? '修改这条安排' : '添加课程安排',
      onBack: () => Navigator.of(context).maybePop(),
      bottomBar: P2ActionBar(
        child: FilledButton(
          key: const Key('meeting-save'),
          onPressed: _saving ? null : _save,
          child: Text(
            _saving
                ? '保存中…'
                : editing
                ? '保存这条安排'
                : '添加到课表',
          ),
        ),
      ),
      body: P2PageList(
        padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 36),
        children: [
          P2PageIntro(
            eyebrow: editing ? 'EDIT · 上课安排' : 'ADD · 课程录入',
            title: editing ? '修改这条安排' : '添加课程安排',
            description: editing ? '修改后，这条安排的相关教学周都会更新。单次变动仍按原始课次保留。' : '',
          ),
          const SizedBox(height: 12),
          P2FormSection(
            key: const Key('p2-meeting-course-card'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('课程信息', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 14),
                if (!editing) ...[
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('复用已有课程')),
                      ButtonSegment(value: true, label: Text('创建新课程')),
                    ],
                    selected: {_newCourse},
                    onSelectionChanged: (value) {
                      FocusScope.of(context).unfocus();
                      setState(() => _newCourse = value.first);
                    },
                  ),
                  const SizedBox(height: 14),
                ],
                AnimatedSize(
                  duration: reduced ? Duration.zero : P2Motion.panel,
                  curve: P2Motion.arrival,
                  alignment: Alignment.topCenter,
                  child: P2ContentTransition(
                    identity: _newCourse,
                    child: _newCourse
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextField(
                                key: const Key('meeting-new-name'),
                                controller: _name,
                                focusNode: _nameFocus,
                                onChanged: (_) {
                                  if (_nameError) {
                                    setState(() => _nameError = false);
                                  }
                                },
                                decoration: InputDecoration(
                                  errorText: _nameError ? '请填写课程完整名称' : null,
                                  labelText: '课程完整名称 *',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ],
                          )
                        : P2DropdownField<String>(
                            key: const Key('meeting-existing-course'),
                            isExpanded: true,
                            initialValue: _courseId,
                            decoration: const InputDecoration(
                              labelText: '已有课程',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              for (final course in schedule.courses)
                                DropdownMenuItem(
                                  value: course.id,
                                  child: Text(
                                    course.fullName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (value) =>
                                setState(() => _courseId = value),
                          ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          P2FormSection(
            key: const Key('p2-meeting-schedule-card'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('上课安排', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 14),
                P2DropdownField<int>(
                  key: const Key('meeting-weekday'),
                  isExpanded: true,
                  initialValue: _weekday,
                  decoration: const InputDecoration(
                    labelText: '星期',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (var i = 1; i <= 7; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(p2Weekdays[i - 1]),
                      ),
                  ],
                  onChanged: (value) =>
                      setState(() => _weekday = value ?? _weekday),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  children: [
                    ChoiceChip(
                      key: const Key('meeting-time-slot'),
                      label: const Text('学校课时'),
                      selected: !_explicitTime,
                      onSelected: schedule.periods.isEmpty
                          ? null
                          : (_) => setState(() => _explicitTime = false),
                    ),
                    ChoiceChip(
                      key: const Key('meeting-time-explicit'),
                      label: const Text('自定义时间'),
                      selected: _explicitTime,
                      onSelected: (_) => setState(() => _explicitTime = true),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_explicitTime)
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('meeting-start-time'),
                          controller: _startTime,
                          keyboardType: TextInputType.datetime,
                          decoration: const InputDecoration(
                            labelText: '开始 HH:mm',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          key: const Key('meeting-end-time'),
                          controller: _endTime,
                          keyboardType: TextInputType.datetime,
                          decoration: const InputDecoration(
                            labelText: '结束 HH:mm',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  )
                else
                P2DropdownField<String>(
                  key: const Key('meeting-slot'),
                  isExpanded: true,
                  initialValue: _slotId,
                  decoration: const InputDecoration(
                    labelText: '课时',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final slot in schedule.periods)
                      DropdownMenuItem(
                        value: slot.id,
                        child: Text(
                          '${displayPeriodLabel(slot.label)}  ${formatClock(slot.startMinute)}–${formatClock(slot.endMinute)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) =>
                      setState(() => _slotId = value ?? _slotId),
                ),
                const SizedBox(height: 18),
                const Text('有效教学周'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final (choice, label) in [
                      (_WeekChoice.all, '全学期'),
                      (_WeekChoice.range, '连续范围'),
                      (_WeekChoice.odd, '单周'),
                      (_WeekChoice.even, '双周'),
                      (_WeekChoice.custom, '指定周'),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: _weekChoice == choice,
                        onSelected: (_) {
                          FocusScope.of(context).unfocus();
                          setState(() => _weekChoice = choice);
                        },
                      ),
                  ],
                ),
                AnimatedSize(
                  duration: reduced ? Duration.zero : P2Motion.panel,
                  curve: P2Motion.arrival,
                  alignment: Alignment.topCenter,
                  child: P2ContentTransition(
                    identity: _weekChoice,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_weekChoice == _WeekChoice.range) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(child: _numberField(_startWeek, '起始周')),
                              const SizedBox(width: 10),
                              Expanded(child: _numberField(_endWeek, '结束周')),
                            ],
                          ),
                        ],
                        if (_weekChoice == _WeekChoice.custom) ...[
                          const SizedBox(height: 10),
                          TextField(
                            controller: _customWeeks,
                            keyboardType: TextInputType.text,
                            decoration: const InputDecoration(
                              labelText: '指定教学周',
                              hintText: '例如 2, 6, 11',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text(
                    '这条安排的教师与地点',
                    style: TextStyle(fontSize: 15),
                  ),
                  subtitle: _detailSummary([
                    _ruleTeacher,
                    _ruleRoom,
                  ], empty: '选填 · 留空沿用课程默认'),
                  shape: const Border(),
                  collapsedShape: const Border(),
                  children: [
                    _textField(_ruleTeacher, '这条安排的教师（选填，留空沿用课程默认）'),
                    const SizedBox(height: 12),
                    _textField(_ruleRoom, '这条安排的地点（选填，留空沿用课程默认）'),
                  ],
                ),
              ],
            ),
          ),
          if (_newCourse) ...[
            const SizedBox(height: 12),
            P2FormSection(
              padding: EdgeInsets.zero,
              child: ExpansionTile(
                key: const Key('meeting-details'),
                title: const Text('课程详细信息'),
                subtitle: _detailSummary(
                  [_defaultRoom, _defaultTeacher],
                  prefix: p2CourseColorNames[_colorIndex],
                  empty: '默认教师与地点（选填）',
                ),
                leading: CircleAvatar(
                  radius: 10,
                  backgroundColor: P2CourseColors(
                    p2CourseColors[_colorIndex].toARGB32(),
                    Theme.of(context).brightness,
                  ).accent,
                ),
                tilePadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                shape: const Border(),
                collapsedShape: const Border(),
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 12),
                      _textField(_defaultTeacher, '默认教师（选填）'),
                      const SizedBox(height: 12),
                      _textField(_defaultRoom, '默认地点（选填）'),
                      const SizedBox(height: 12),
                      const Text('课程颜色 · 选择便于辨认的主题色'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (var i = 0; i < p2CourseColors.length; i++)
                            ChoiceChip(
                              label: Text(p2CourseColorNames[i]),
                              avatar: CircleAvatar(
                                radius: 8,
                                backgroundColor: P2CourseColors(
                                  p2CourseColors[i].toARGB32(),
                                  Brightness.light,
                                ).accent,
                              ),
                              labelStyle: TextStyle(
                                color: P2CourseColors(
                                  p2CourseColors[i].toARGB32(),
                                  Brightness.light,
                                ).ink,
                              ),
                              checkmarkColor: P2CourseColors(
                                p2CourseColors[i].toARGB32(),
                                Brightness.light,
                              ).ink,
                              selected: _colorIndex == i,
                              backgroundColor: p2CourseColors[i],
                              selectedColor: p2CourseColors[i],
                              onSelected: (_) =>
                                  setState(() => _colorIndex = i),
                            ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),

          if (editing)
            TextButton.icon(
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('删除这条安排'),
            ),
        ],
      ),
    );
  }

  Widget _detailSummary(
    List<TextEditingController> fields, {
    String? prefix,
    required String empty,
  }) => ListenableBuilder(
    listenable: Listenable.merge(fields),
    builder: (context, _) {
      final values = fields
          .map((f) => f.text.trim())
          .where((value) => value.isNotEmpty)
          .join(' · ');
      return Text(
        [?prefix, values.isEmpty ? empty : values].join(' · '),
        style: const TextStyle(fontSize: 13),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    },
  );

  Widget _textField(TextEditingController controller, String label) =>
      TextField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      );

  Widget _numberField(TextEditingController controller, String label) =>
      TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      );
}

class P2CoursePage extends StatefulWidget {
  const P2CoursePage({super.key, required this.store, required this.courseId});
  final P2Store store;
  final String courseId;

  @override
  State<P2CoursePage> createState() => _P2CoursePageState();
}

class _P2CoursePageState extends State<P2CoursePage> {
  late final Course _original = widget.store.snapshot!.courses.singleWhere(
    (item) => item.id == widget.courseId,
  );
  late final _name = TextEditingController(text: _original.fullName);
  late final _short = TextEditingController(text: _original.shortName ?? '');
  late final _teacher = TextEditingController(text: _original.teacher ?? '');
  late final _room = TextEditingController(text: _original.room ?? '');
  late int? _colorIndex = () {
    final index = p2CourseColors.indexWhere(
      (item) => item.toARGB32() == _original.colorValue,
    );
    return index < 0 ? null : index;
  }();
  bool _saving = false;
  String? _deleteError;
  int get _meetingCount => widget.store.snapshot!.rules
      .where((r) => r.courseId == widget.courseId)
      .length;
  int get _makeupCount => widget.store.snapshot!.additions
      .where((a) => a.courseId == widget.courseId)
      .length;
  bool get _referenced => _meetingCount + _makeupCount > 0;

  @override
  void dispose() {
    _name.dispose();
    _short.dispose();
    _teacher.dispose();
    _room.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      showP2Error(context, StateError('课程名称不能为空'));
      return;
    }
    try {
      setState(() => _saving = true);
      await widget.store.apply(
        (current) => ScheduleEditing.updateCourse(
          current,
          Course(
            id: _original.id,
            fullName: _name.text.trim(),
            shortName: _emptyToNull(_short.text),
            teacher: _emptyToNull(_teacher.text),
            room: _emptyToNull(_room.text),
            colorValue: _colorIndex == null
                ? _original.colorValue
                : p2CourseColors[_colorIndex!].toARGB32(),
            iconKey: _original.iconKey,
          ),
        ),
      );
      widget.store.announceSaved(message: '已保存课程信息', courseId: _original.id);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) showP2Error(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    if (_saving || _referenced) return;
    final confirmed = await showP2Dialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除课程基本信息？'),
        content: const Text('只有没有上课安排和单次补课的课程才能删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('保留'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('删除课程'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      setState(() {
        _saving = true;
        _deleteError = null;
      });
      await widget.store.apply(
        (current) => ScheduleEditing.removeCourse(current, _original.id),
      );
      widget.store.announceSaved(message: '已删除课程信息');
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _deleteError = p2ErrorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => P2BrandedScaffold(
    title: '修改课程基本信息',
    onBack: () => Navigator.maybePop(context),
    body: SafeArea(
      child: P2PageList(
        padding: const EdgeInsets.fromLTRB(20, p2BackToolbarExtent + 8, 20, 36),
        children: [
          const P2PageIntro(eyebrow: '', title: '修改课程基本信息', description: ''),
          const Text('名称、默认教师、地点与颜色会影响这门课程的所有相关安排；单次或安排级覆盖仍优先。'),
          const SizedBox(height: 18),
          for (final (controller, label) in [
            (_name, '课程完整名称 *'),
            (_short, '简称（选填）'),
            (_teacher, '默认教师（选填）'),
            (_room, '默认地点（选填）'),
          ]) ...[
            TextField(
              controller: controller,
              decoration: InputDecoration(
                labelText: label,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
          ],
          const Text('课程颜色'),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (var i = 0; i < p2CourseColors.length; i++)
                ChoiceChip(
                  label: Text('${i + 1}'),
                  labelStyle: TextStyle(
                    color: P2CourseColors(
                      p2CourseColors[i].toARGB32(),
                      Brightness.light,
                    ).ink,
                  ),
                  checkmarkColor: P2CourseColors(
                    p2CourseColors[i].toARGB32(),
                    Brightness.light,
                  ).ink,
                  selected: _colorIndex == i,
                  backgroundColor: p2CourseColors[i],
                  selectedColor: p2CourseColors[i],
                  onSelected: (_) => setState(() => _colorIndex = i),
                ),
            ],
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '保存中…' : '保存课程基本信息'),
          ),
          TextButton.icon(
            onPressed: _saving || _referenced ? null : _delete,
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('删除课程'),
          ),
          if (_referenced)
            Semantics(
              key: const Key('course-delete-disabled-reason'),
              liveRegion: true,
              child: Text(
                '这门课程还有 $_meetingCount 条上课安排、$_makeupCount 条单次补课。请先在课程管理中移除这些安排，再删除课程信息。',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.6,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (_deleteError != null)
            Semantics(
              liveRegion: true,
              child: Text(
                _deleteError!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 13,
                  height: 1.6,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class P2SinglePage extends StatefulWidget {
  const P2SinglePage({
    super.key,
    required this.store,
    required this.occurrence,
    this.group = const [],
  });
  final P2Store store;
  final ResolvedOccurrence occurrence;

  /// R13: back-to-back periods shown as one merged block ("· 2 节"). Every
  /// member gets its own change, so "这一次停课" stops the whole block (and
  /// every reminder in it) instead of only its first period. Empty = just
  /// [occurrence].
  final List<ResolvedOccurrence> group;

  @override
  State<P2SinglePage> createState() => _P2SinglePageState();
}

class _P2SinglePageState extends State<P2SinglePage> {
  late final List<ResolvedOccurrence> _members = () {
    final list = widget.group.length > 1
        ? ([...widget.group]
            ..sort((a, b) => a.startMinute.compareTo(b.startMinute)))
        : [widget.occurrence];
    return list.where((o) => o.ruleId != null).toList();
  }();
  bool get _merged => _members.length > 1;
  late final Map<String, OccurrenceChange?> _previous = {
    for (final o in _members)
      o.originId: widget.store.snapshot!.effectiveChanges[o.originId],
  };
  late final OccurrenceChange? _existing = _previous[_members.first.originId];
  late CalendarDate _date = _members.first.actualDate;
  late int _start = _members.first.startMinute;
  late int _end = _members.last.endMinute;
  late final _teacher = TextEditingController(
    text: _existing?.teacherOverride ?? '',
  );
  late final _room = TextEditingController(text: _existing?.roomOverride ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _teacher.dispose();
    _room.dispose();
    super.dispose();
  }

  static CalendarDate _originOf(ResolvedOccurrence o) =>
      CalendarDate.parse(o.originId.substring(o.originId.lastIndexOf('@') + 1));

  CalendarDate get _originDate => _originOf(_members.first);

  /// One change per member. The date and room/teacher apply to each; a new
  /// start moves the whole block (durations and breaks kept); a new end
  /// only stretches or trims the last period.
  List<OccurrenceChange> _changes({required bool cancel}) {
    final shift = _start - _members.first.startMinute;
    final out = <OccurrenceChange>[];
    for (var i = 0; i < _members.length; i++) {
      final o = _members[i];
      final revision = (_previous[o.originId]?.revision ?? 0) + 1;
      if (cancel) {
        out.add(
          OccurrenceChange.cancel(
            ruleId: o.ruleId!,
            originalDate: _originOf(o),
            revision: revision,
          ),
        );
        continue;
      }
      final start = o.startMinute + shift;
      final end = i == _members.length - 1 ? _end : o.endMinute + shift;
      if (start < 0 || end <= start || end > 24 * 60) {
        throw const FormatException('调整后的时间超出当天范围，请检查开始和结束时间');
      }
      out.add(
        OccurrenceChange.replace(
          ruleId: o.ruleId!,
          originalDate: _originOf(o),
          revision: revision,
          actualDate: _date,
          startMinute: start,
          endMinute: end,
          teacherOverride: _emptyToNull(_teacher.text),
          roomOverride: _emptyToNull(_room.text),
        ),
      );
    }
    return out;
  }

  Future<void> _save({bool cancel = false}) async {
    try {
      setState(() => _saving = true);
      final changes = _changes(cancel: cancel);
      // Moving a block later: write the last period first, so an earlier
      // period never lands on a later one's still-unchanged slot and trips
      // the strict conflict check (and the reverse when moving earlier).
      final ordered = _start > _members.first.startMinute
          ? changes.reversed.toList()
          : changes;
      await widget.store.apply((current) {
        var next = current;
        for (final change in ordered) {
          next = ScheduleEditing.putChange(next, change);
        }
        return next;
      });
      final previous = Map.of(_previous);
      final store = widget.store;
      final n = changes.length;
      widget.store.announceSaved(
        message: cancel
            ? (n > 1 ? '已设置这一次停课（连上的 $n 节）' : '已设置这一次停课')
            : (n > 1 ? '已保存这一次课程（连上的 $n 节）' : '已保存这一次课程'),
        originId: cancel ? null : _members.first.originId,
        undo: () async {
          await store.apply((current) {
            var next = current;
            for (final change in changes) {
              next = ScheduleEditing.removeChange(next, change.originId);
            }
            for (final change in changes) {
              final before = previous[change.originId];
              if (before != null) {
                next = ScheduleEditing.putChange(
                  next,
                  before,
                  allowConflicts: true,
                );
              }
            }
            return next;
          });
          store.announceSaved(message: '已撤销');
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) showP2Error(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => P2BrandedScaffold(
    title: '只改这一次',
    onBack: () => Navigator.maybePop(context),
    body: SafeArea(
      child: P2PageList(
        padding: const EdgeInsets.fromLTRB(20, p2BackToolbarExtent + 8, 20, 36),
        children: [
          const P2PageIntro(eyebrow: '', title: '只改这一次', description: ''),
          Text(
            widget.occurrence.title,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            _merged
                ? '原课次：${_originDate.iso}，${formatClock(_members.first.startMinute)}–${formatClock(_members.last.endMinute)}，连上的 ${_members.length} 节。下面的修改会同时应用到这 ${_members.length} 节：日期和教室每节都改；改开始时间整体平移，改结束时间只调整最后一节。不改变其他教学周。'
                : '原课次：${_originDate.iso}。下面的修改只影响这一节，不改变其他教学周。',
          ),
          const SizedBox(height: 22),
          P2DateField(
            label: '实际日期',
            value: _date,
            onChanged: (value) => setState(() => _date = value),
          ),
          const SizedBox(height: 12),
          P2ClockField(
            label: '实际开始',
            value: _start,
            onChanged: (value) => setState(() => _start = value),
          ),
          const SizedBox(height: 12),
          P2ClockField(
            label: '实际结束',
            allowEndOfDay: true,
            value: _end,
            onChanged: (value) => setState(() => _end = value),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _teacher,
            decoration: const InputDecoration(
              labelText: '本次教师（选填）',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          // R12f: show what it is now, so changing one room needs no memory.
          TextField(
            controller: _room,
            decoration: InputDecoration(
              labelText: '本次地点（选填）',
              hintText: (widget.occurrence.room ?? '').trim().isEmpty
                  ? '留空沿用原地点'
                  : '原地点：${widget.occurrence.room!.trim()}，留空沿用',
              floatingLabelBehavior: FloatingLabelBehavior.always,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('single-save'),
            onPressed: _saving ? null : _save,
            child: const Text('保存这一次'),
          ),
          TextButton.icon(
            onPressed: _saving ? null : () => _save(cancel: true),
            icon: const Icon(Icons.event_busy_rounded),
            label: const Text('这一次停课'),
          ),
        ],
      ),
    ),
  );
}

class P2MakeupPage extends StatefulWidget {
  const P2MakeupPage({
    super.key,
    required this.store,
    this.initialDate,
    this.editingId,
  });
  final P2Store store;
  final CalendarDate? initialDate;
  final String? editingId;

  @override
  State<P2MakeupPage> createState() => _P2MakeupPageState();
}

class _P2MakeupPageState extends State<P2MakeupPage> {
  AddedOccurrence? _existing;
  String? _courseId;
  CalendarDate? _date;
  int? _start;
  int? _end;
  final _teacher = TextEditingController();
  final _room = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final schedule = widget.store.snapshot!;
    if (widget.editingId != null) {
      _existing = schedule.additions.singleWhere(
        (item) => item.id == widget.editingId,
      );
    }
    _courseId =
        _existing?.courseId ??
        (schedule.courses.isEmpty ? null : schedule.courses.first.id);
    _date = _existing?.actualDate ?? widget.initialDate;
    _start = _existing?.startMinute;
    _end = _existing?.endMinute;
    _teacher.text = _existing?.teacherOverride ?? '';
    _room.text = _existing?.roomOverride ?? '';
  }

  @override
  void dispose() {
    _teacher.dispose();
    _room.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_courseId == null || _date == null || _start == null || _end == null) {
      showP2Error(context, StateError('请选择课程、日期和实际开始结束时间'));
      return;
    }
    try {
      final added = AddedOccurrence(
        id: _existing?.id ?? widget.store.newId('makeup'),
        courseId: _courseId!,
        actualDate: _date!,
        startMinute: _start!,
        endMinute: _end!,
        teacherOverride: _emptyToNull(_teacher.text),
        roomOverride: _emptyToNull(_room.text),
      );
      setState(() => _saving = true);
      await widget.store.apply(
        (current) => _existing == null
            ? ScheduleEditing.addMakeup(current, added)
            : ScheduleEditing.updateMakeup(current, added),
      );
      widget.store.announceSaved(message: '已保存单次补课', originId: added.id);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) showP2Error(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    try {
      await widget.store.apply(
        (current) => ScheduleEditing.removeMakeup(current, _existing!.id),
      );
      widget.store.announceSaved(message: '已删除单次补课');
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) showP2Error(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final courses = widget.store.snapshot!.courses;
    return P2BrandedScaffold(
      title: _existing == null ? '添加单次补课' : '修改单次补课',
      onBack: () => Navigator.maybePop(context),
      bottomBar: P2ActionBar(
        child: FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('保存单次补课'),
        ),
      ),
      body: SafeArea(
        child: P2PageList(
          padding: const EdgeInsets.fromLTRB(
            20,
            p2BackToolbarExtent + 8,
            20,
            36,
          ),
          children: [
            P2PageIntro(
              eyebrow: '',
              title: _existing == null ? '添加单次补课' : '修改单次补课',
              description: '',
            ),
            const Text('补课是独立的一次安排，不会更改课程原有教学周。'),
            const SizedBox(height: 18),
            if (courses.isEmpty)
              const Text('请先添加至少一门课程。')
            else
              P2DropdownField<String>(
                initialValue: _courseId,
                decoration: const InputDecoration(
                  labelText: '课程',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final course in courses)
                    DropdownMenuItem(
                      value: course.id,
                      child: Text(course.fullName),
                    ),
                ],
                onChanged: (value) => setState(() => _courseId = value),
              ),
            const SizedBox(height: 14),
            P2DateField(
              label: '补课日期',
              value: _date,
              onChanged: (value) => setState(() => _date = value),
            ),
            const SizedBox(height: 12),
            P2ClockField(
              label: '补课开始',
              value: _start,
              onChanged: (value) => setState(() => _start = value),
            ),
            const SizedBox(height: 12),
            P2ClockField(
              label: '补课结束',
              allowEndOfDay: true,
              value: _end,
              onChanged: (value) => setState(() => _end = value),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _teacher,
              decoration: const InputDecoration(
                labelText: '本次教师（选填）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _room,
              decoration: const InputDecoration(
                labelText: '本次地点（选填）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),

            if (_existing != null)
              TextButton.icon(
                onPressed: _delete,
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('删除这次补课'),
              ),
          ],
        ),
      ),
    );
  }
}

String? _emptyToNull(String value) =>
    value.trim().isEmpty ? null : value.trim();


/// Parses `H:mm` / `HH:mm` (also full-width colon) into minutes of day.
int? p2ParseClock(String text) {
  final match = RegExp(r'^\s*(\d{1,2})[:：](\d{2})\s*$').firstMatch(text);
  if (match == null) return null;
  final h = int.parse(match.group(1)!), m = int.parse(match.group(2)!);
  if (h > 24 || m > 59 || (h == 24 && m != 0)) return null;
  return h * 60 + m;
}


/// Parses "1-8, 10，12~16" style week lists into a set (R12 detail audit #4).
Set<int> p2ParseWeekList(String text, int totalWeeks) {
  final out = <int>{};
  for (final part in text.split(RegExp(r'[,，、;；\s]+'))) {
    if (part.isEmpty) continue;
    final range = RegExp(r'^(\d+)\s*[-–—~～至到]\s*(\d+)$').firstMatch(part);
    if (range != null) {
      final a = int.parse(range.group(1)!), b = int.parse(range.group(2)!);
      if (b < a) throw StateError('“$part”的结束周早于起始周');
      if (a < 1 || b > totalWeeks) throw StateError('本学期只有 $totalWeeks 周');
      for (var w = a; w <= b; w++) {
        out.add(w);
      }
      continue;
    }
    final n = int.tryParse(part);
    if (n == null) {
      throw StateError('周次只能填 1–$totalWeeks 的数字，可用逗号或“-”，如 1-8,10');
    }
    if (n < 1 || n > totalWeeks) throw StateError('本学期只有 $totalWeeks 周');
    out.add(n);
  }
  if (out.isEmpty) throw StateError('请至少填写一个周次');
  return out;
}
