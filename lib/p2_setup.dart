import 'package:flutter/material.dart';

import 'p2_csv_import.dart';
import 'local_preferences.dart';
import 'p2_term_weeks.dart';
import 'p2_timetables.dart';
import 'week_grid.dart';

import 'domain/calendar.dart';
import 'domain/models.dart';
import 'domain/period_naming.dart';
import 'domain/schedule_editing.dart';
import 'p2_inputs.dart';
import 'p2_motion.dart';
import 'p2_store.dart';
import 'p2_setup_progress.dart';
import 'p2_visual.dart';

String p2ErrorMessage(Object error) => switch (error) {
  ScheduleConflictException conflict =>
    '课程时间冲突：${conflict.conflicts.first.first.title} 与 '
        '${conflict.conflicts.first.second.title} 在 '
        '${conflict.conflicts.first.actualDate.iso} 重叠',
  _ => _friendly(
    error.toString().replaceFirst(
      RegExp(r'^(Bad state|Invalid argument\(s\)|Invalid argument): '),
      '',
    ),
  ),
};

/// Never surface raw English exception text to students (R12 audit #4).
String _friendly(String message) =>
    RegExp(r'[\u4e00-\u9fff]').hasMatch(message) ? message : '输入有误，请检查后再试';

void showP2Error(BuildContext context, Object error) {
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(p2ErrorMessage(error))));
}

class P2Setup extends StatefulWidget {
  const P2Setup({
    super.key,
    required this.store,
    this.isAdditionalTimetable = false,
  });

  final P2Store store;
  final bool isAdditionalTimetable;

  @override
  State<P2Setup> createState() => _P2SetupState();
}

class _P2SetupState extends State<P2Setup> with SingleTickerProviderStateMixin {
  CalendarDate? _monday;
  final _weeks = TextEditingController();
  TeachingTerm? _term;
  bool _manual = false;
  late final AnimationController _stage = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    value: 1,
  );
  bool _switching = false;

  Future<void> _chooseManual(bool manual) async {
    if (_switching) return;
    _switching = true;
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (!reduced) await _stage.reverse();
    if (!mounted) return;
    setState(() => _manual = manual);
    if (reduced) {
      _stage.value = 1;
    } else {
      await _stage.forward();
    }
    _switching = false;
  }

  @override
  void dispose() {
    _weeks.dispose();
    _stage.dispose();
    super.dispose();
  }

  Future<void> _switchTo(TeachingTerm? term) async {
    if (_switching) return;
    _switching = true;
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (!reduced) await _stage.reverse();
    if (!mounted) return;
    setState(() => _term = term);
    if (reduced) {
      _stage.value = 1;
    } else {
      await _stage.forward();
    }
    _switching = false;
  }

  void _openImport({required bool pickOnOpen}) =>
      Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => P2CsvImportPage(
            store: widget.store,
            onboarding: !widget.isAdditionalTimetable,
            pickOnOpen: pickOnOpen,
          ),
        ),
      );

  void _openExample() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (pageContext) => P2BrandedScaffold(
        title: '示例课表',
        onBack: () => Navigator.of(pageContext).maybePop(),
        body: P2PageList(
          padding: const EdgeInsets.fromLTRB(
            18,
            p2BackToolbarExtent + 8,
            18,
            36,
          ),
          children: const [
            P2PageIntro(title: '示例课表', description: '仅供预览，不会保存到你的课表。'),
            SizedBox(height: 16),
            WeekGrid(),
          ],
        ),
      ),
    ),
  );

  void _next() {
    final total = int.tryParse(_weeks.text.trim());
    if (_monday == null || total == null || total < 1 || total > 60) {
      showP2Error(context, StateError('请选择首教学周周一，并填写 1–60 教学周'));
      return;
    }
    try {
      _switchTo(
        TeachingTerm(
          id: widget.store.newId('term'),
          firstMonday: _monday!,
          totalWeeks: total,
        ),
      );
    } catch (error) {
      showP2Error(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final term = _term;
    final stage = _stage.drive(CurveTween(curve: P2Motion.arrival));
    return P2BrandedScaffold(
      title: !_manual
          ? '开始使用'
          : term == null
          ? '校历时间设置'
          : '建立学校作息',
      onBack: term == null
          ? (_manual ? () => _chooseManual(false) : null)
          : () => _switchTo(null),
      body: FadeTransition(
        opacity: stage,
        child: SlideTransition(
          position: stage.drive(
            Tween(begin: const Offset(0, 0.025), end: Offset.zero),
          ),
          child: !_manual
              ? P2PageList(
                  key: const ValueKey('setup-welcome-scroll'),
                  padding: const EdgeInsets.fromLTRB(
                    18,
                    p2ToolbarExtent + 8,
                    18,
                    36,
                  ),
                  children: [
                    if (widget.isAdditionalTimetable) ...[
                      Text(
                        '正在建立：${widget.store.activeTimetableName}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextButton.icon(
                        key: const Key('setup-switch-timetable'),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                P2TimetablesPage(store: widget.store),
                          ),
                        ),
                        icon: const Icon(Icons.swap_horiz_rounded),
                        label: const Text('切换已有课表'),
                      ),
                      const SizedBox(height: 12),
                    ],
                    const P2PageIntro(
                      title: '开始使用',
                      description: '先导入已有课表，或手动建立一份。',
                    ),
                    const SizedBox(height: 20),
                    P2FormSection(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          FilledButton.icon(
                            key: const Key('setup-entry-csv'),
                            onPressed: () => _openImport(pickOnOpen: true),
                            icon: const Icon(Icons.upload_file_rounded),
                            label: const Text('导入课表'),
                          ),
                          const SizedBox(height: 5),
                          const Text(
                            'CSV、Excel（XLSX）、ICS 或课汐备份',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12),
                          ),
                          TextButton(
                            onPressed: () => _openImport(pickOnOpen: false),
                            child: const Text('导入草稿与模板'),
                          ),
                          const Divider(),
                          OutlinedButton.icon(
                            key: const Key('setup-entry-manual'),
                            onPressed: () => _chooseManual(true),
                            icon: const Icon(Icons.edit_calendar_rounded),
                            label: const Text('手动建立'),
                          ),
                          if (!widget.isAdditionalTimetable)
                            TextButton.icon(
                              key: const Key('setup-entry-example'),
                              onPressed: _openExample,
                              icon: const Icon(Icons.visibility_outlined),
                              label: const Text('看看示例课表'),
                            ),
                        ],
                      ),
                    ),
                  ],
                )
              : term == null
              ? P2PageList(
                  key: const ValueKey('setup-calendar-scroll'),
                  padding: const EdgeInsets.fromLTRB(
                    18,
                    p2BackToolbarExtent + 8,
                    18,
                    36,
                  ),
                  children: [
                    const P2SetupProgress(step: 1),
                    const P2PageIntro(
                      eyebrow: 'START · 开始使用',
                      title: '校历时间设置',
                      description: '设置教学周起始日期，请根据学校校历或课表第一周第一天的日期填写。',
                    ),
                    const SizedBox(height: 20),
                    P2FormSection(
                      key: const Key('p2-setup-term-card'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          P2DateField(
                            label: '第一教学周的周一',
                            value: _monday,
                            onlyMondays: true,
                            onChanged: (date) => setState(() => _monday = date),
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            key: const Key('setup-total-weeks'),
                            controller: _weeks,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: '总教学周数',
                              hintText: '按学校校历填写',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      key: const Key('setup-next'),
                      onPressed: _next,
                      child: const Text('下一步 · 设置作息'),
                    ),
                  ],
                )
              : P2SlotEditor(
                  key: const Key('setup-slot-editor'),
                  onboarding: true,
                  confirmLabel: widget.isAdditionalTimetable
                      ? '确认时间表 · 完成课表'
                      : '确认时间表 · 界面设置',
                  onConfirm: (periods) async {
                    final targetId = widget.store.activeTimetableId;
                    final targetRevision = widget.store.snapshot!.revision;
                    try {
                      // Persist the optional stages before creating the term.
                      // A restart resumes them; existing terms are unaffected.
                      await widget.store.savePreferences(
                        widget.store.preferences.copyWith(
                          optionalSetupStage: widget.isAdditionalTimetable
                              ? OptionalSetupStage.done
                              : OptionalSetupStage.appearance,
                          setupCsvPending: false,
                        ),
                      );
                      await widget.store.apply((current) {
                        if (!mounted ||
                            widget.store.activeTimetableId != targetId ||
                            current.revision != targetRevision ||
                            current.term != null) {
                          throw StateError('课表已变化，请重新打开新课表设置');
                        }
                        return ScheduleEditing.initialize(
                          term: term,
                          periods: periods,
                          revision: current.revision,
                        );
                      });
                      widget.store.announceSaved(message: '课表设置已完成');
                    } catch (_) {
                      rethrow;
                    }
                  },
                ),
        ),
      ),
    );
  }
}

class P2TimesPage extends StatelessWidget {
  const P2TimesPage({super.key, required this.store});
  final P2Store store;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final schedule = store.snapshot!;
      return P2BrandedScaffold(
        title: '建立学校作息',
        onBack: () => Navigator.maybePop(context),
        body: P2SlotEditor(
          initial: schedule.periods,
          calendarSettings: Material(
            type: MaterialType.transparency,
            child: ListTile(
              key: const Key('school-term-weeks-entry'),
              contentPadding: EdgeInsets.zero,
              title: const Text('校历时间设置'),
              subtitle: Text(
                '${schedule.term!.totalWeeks} 周 · 起始 ${schedule.term!.firstMonday.iso}',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => P2TermWeeksPage(store: store),
                ),
              ),
            ),
          ),
          confirmLabel: '保存学校作息',
          onConfirm: (periods) async {
            if (schedule.rules.isNotEmpty) {
              final proceed = await showP2Dialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('调整作息会影响已有课程'),
                  content: const Text('使用这些课时的课程会按新的实际时间显示。删除已被课程使用的课时会被阻止。'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('继续检查'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('确认修改'),
                    ),
                  ],
                ),
              );
              if (proceed != true) return;
            }
            await store.apply(
              (current) => ScheduleEditing.updatePeriods(current, periods),
            );
            store.announceSaved(message: '已保存学校作息');
            if (context.mounted) Navigator.pop(context, true);
          },
        ),
      );
    },
  );
}

class _SlotDraft {
  const _SlotDraft(this.id, this.label, this.start, this.end);
  final String id;
  final String label;
  final int start;
  final int end;
  _SlotDraft copy({String? label, int? start, int? end}) =>
      _SlotDraft(id, label ?? this.label, start ?? this.start, end ?? this.end);
}

class P2SlotEditor extends StatefulWidget {
  const P2SlotEditor({
    super.key,
    this.initial = const [],
    this.onboarding = false,
    this.confirmLabel = '确认时间表 · 进入空课表',
    this.calendarSettings,
    required this.onConfirm,
  });

  final List<PeriodSlot> initial;
  final bool onboarding;
  final String confirmLabel;
  final Widget? calendarSettings;
  final Future<void> Function(List<PeriodSlot>) onConfirm;

  @override
  State<P2SlotEditor> createState() => _P2SlotEditorState();
}

class _SchoolSession {
  _SchoolSession(this.name, this.kind, {this.optional = false})
    : enabled = !optional;
  final String name;
  final SchoolSession kind;
  final bool optional;
  bool enabled;
  String get keyName => kind.name;
  final lesson = TextEditingController(text: '45');
  final rest = TextEditingController(text: '10');
  final count = TextEditingController(text: '0');
  int? firstStart;
  List<_SlotDraft> slots = [];
  void dispose() {
    lesson.dispose();
    rest.dispose();
    count.dispose();
  }
}

class _P2SlotEditorState extends State<P2SlotEditor> {
  final Set<String> _expandedSlots = {};
  final _earlyReading = _SchoolSession(
    '早读',
    SchoolSession.earlyReading,
    optional: true,
  );
  final _morning = _SchoolSession('上午', SchoolSession.morning);
  final _afternoon = _SchoolSession('下午', SchoolSession.afternoon);
  final _eveningStudy = _SchoolSession(
    '晚自习',
    SchoolSession.eveningStudy,
    optional: true,
  );
  bool _handEdited = false, _saving = false;
  List<_SchoolSession> get _allSessions => [
    _earlyReading,
    _morning,
    _afternoon,
    _eveningStudy,
  ];
  List<_SchoolSession> get _sessions =>
      _allSessions.where((s) => s.enabled).toList();
  List<_SlotDraft> get _drafts => [
    for (final session in _sessions) ...session.slots,
  ];

  @override
  void initState() {
    super.initState();
    final saved = [...widget.initial]
      ..sort((a, b) => a.order.compareTo(b.order));
    for (final slot in saved) {
      final session = switch (slot.session) {
        SchoolSession.earlyReading => _earlyReading,
        SchoolSession.morning => _morning,
        SchoolSession.afternoon => _afternoon,
        SchoolSession.eveningStudy => _eveningStudy,
        null => slot.startMinute < 720 ? _morning : _afternoon,
      };
      session.enabled = true;
      session.slots.add(
        _SlotDraft(
          slot.id,
          displayPeriodLabel(slot.label),
          slot.startMinute,
          slot.endMinute,
        ),
      );
    }
    for (final session in _allSessions) {
      session.count.text = '${session.slots.length}';
      if (session.slots.isNotEmpty) {
        session.firstStart = session.slots.first.start;
        session.lesson.text =
            '${session.slots.first.end - session.slots.first.start}';
        if (session.slots.length > 1) {
          final gap = session.slots[1].start - session.slots.first.end;
          if (gap >= 0) session.rest.text = '$gap';
        }
      }
    }
  }

  @override
  void dispose() {
    for (final session in _allSessions) {
      session.dispose();
    }
    super.dispose();
  }

  Future<void> _generate() async {
    FocusManager.instance.primaryFocus?.unfocus();
    // Validate every section before displaying a replacement confirmation.
    final generated = <_SchoolSession, List<TimeRange>>{};
    try {
      var total = 0;
      for (final session in _allSessions) {
        final count = session.enabled
            ? int.tryParse(session.count.text.trim())
            : 0;
        if (count == null || count < 0 || count > 24) {
          throw StateError('${session.name}课时数请填写 0–24，0 表示没有课');
        }
        total += count;
        if (count == 0) {
          generated[session] = [];
          continue;
        }
        final lesson = int.tryParse(session.lesson.text.trim());
        final rest = int.tryParse(session.rest.text.trim());
        if (session.firstStart == null ||
            lesson == null ||
            lesson < 1 ||
            rest == null ||
            rest < 0) {
          throw StateError('请填写${session.name}第一节开始时间、课时和课间分钟');
        }
        final times = generatePeriods(
          firstStartMinute: session.firstStart!,
          lessonMinutes: lesson,
          breakMinutes: rest,
          count: count,
        );
        generated[session] = times;
      }
      if (total < 1 || total > 24) throw StateError('全天合计请设置 1–24 节课');
      final allTimes = [
        for (final entry in generated.entries)
          for (var i = 0; i < entry.value.length; i++)
            (time: entry.value[i], label: '${entry.key.name}第 ${i + 1} 节'),
      ];
      for (var i = 0; i < allTimes.length; i++) {
        for (var j = i + 1; j < allTimes.length; j++) {
          if (allTimes[i].time.startMinute < allTimes[j].time.endMinute &&
              allTimes[j].time.startMinute < allTimes[i].time.endMinute) {
            throw StateError(
              '${allTimes[i].label} 和 ${allTimes[j].label} 时间重叠，请调整起止时间',
            );
          }
        }
      }
    } catch (error) {
      showP2Error(context, error);
      return;
    }
    if (_drafts.isNotEmpty && (_handEdited || widget.initial.isNotEmpty)) {
      final proceed = await showP2Dialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('重新生成会替换当前预览'),
          content: const Text(
            '你手动修改的时间不会保留。已有课时标识保持对应；删除已被课程使用的课时会被阻止。确认重新生成吗？',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('保留修改'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('重新生成'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }
    final used = {
      ...widget.initial.map((slot) => slot.id),
      ..._drafts.map((d) => d.id),
    };
    var offset = 0;
    var regularOffset = 0;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    setState(() {
      for (final session in _allSessions) {
        final old = session.slots;
        final times = generated[session]!;
        session.slots = [
          for (var i = 0; i < times.length; i++)
            _SlotDraft(
              i < old.length
                  ? old[i].id
                  : used.contains('slot-${offset + i + 1}')
                  ? 'slot-$stamp-${session.keyName}-$i'
                  : 'slot-${offset + i + 1}',
              i < old.length && !RegExp(r'^第\s*\d+\s*节$').hasMatch(old[i].label)
                  ? old[i].label
                  : session.optional
                  ? (times.length == 1
                        ? session.name
                        : '${session.name} ${i + 1}')
                  : '第 ${regularOffset + i + 1} 节',
              times[i].startMinute,
              times[i].endMinute,
            ),
        ];
        used.addAll(session.slots.map((d) => d.id));
        offset += times.length;
        if (!session.optional) regularOffset += times.length;
      }
      _handEdited = false;
    });
  }

  void _replace(_SchoolSession session, int index, _SlotDraft next) =>
      setState(() {
        // Membership is explicit: changing the clock never moves a period
        // into another section, including a morning period after 12:00.
        session.slots[index] = next;
        _handEdited = true;
      });

  void _reorder(_SchoolSession session, int oldIndex, int newIndex) {
    if (_saving || oldIndex == newIndex) return;
    setState(() {
      final item = session.slots.removeAt(oldIndex);
      session.slots.insert(newIndex, item);
      _handEdited = true;
    });
  }

  Widget _dragProxy(Widget child, int index, Animation<double> animation) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: animation,
      child: Material(type: MaterialType.transparency, child: child),
      builder: (context, child) {
        final lift = reduced
            ? 0.0
            : P2Motion.arrival.transform(animation.value);
        return Transform.scale(
          scale: 1 + lift * .015,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF30496F).withValues(alpha: lift * .15),
                  blurRadius: 18 * lift,
                  offset: Offset(0, 6 * lift),
                ),
              ],
            ),
            child: child,
          ),
        );
      },
    );
  }

  void _add(_SchoolSession session) {
    if (session.slots.isEmpty && session.firstStart == null) {
      showP2Error(context, StateError('请先选择${session.name}第一节开始时间'));
      return;
    }
    if (_drafts.length >= 24) {
      showP2Error(context, StateError('一天最多设置 24 节课'));
      return;
    }
    final start = session.slots.isEmpty
        ? session.firstStart!
        : session.slots.last.end + (int.tryParse(session.rest.text) ?? 10);
    final lesson = int.tryParse(session.lesson.text) ?? 45;
    if (start < 0 || start >= 1440 || lesson < 1 || start + lesson > 1440) {
      showP2Error(context, StateError('${session.name}已无可添加的时间，请检查首节或最后一节时间'));
      return;
    }
    setState(() {
      final draft = _SlotDraft(
        'slot-${DateTime.now().microsecondsSinceEpoch}',
        session.optional
            ? (session.slots.isEmpty
                  ? session.name
                  : '${session.name} ${session.slots.length + 1}')
            : '第 ${_sessions.where((s) => !s.optional).fold<int>(0, (n, s) => n + s.slots.length) + 1} 节',
        start,
        start + lesson,
      );
      session.slots.add(draft);
      _expandedSlots.add(draft.id);
      _handEdited = true;
    });
  }

  Future<void> _save() async {
    if (_drafts.isEmpty) {
      showP2Error(context, StateError('请先生成或添加至少一节课'));
      return;
    }
    try {
      final drafts = _drafts;
      final membership = {
        for (final session in _sessions)
          for (final draft in session.slots) draft.id: session.kind,
      };
      final periods = canonicalPeriods([
        for (var i = 0; i < drafts.length; i++)
          PeriodSlot(
            id: drafts[i].id,
            label: drafts[i].label.trim(),
            startMinute: drafts[i].start,
            endMinute: drafts[i].end,
            order: i,
            session: membership[drafts[i].id],
          ),
      ]);
      final overlaps = findPeriodOverlaps(periods);
      if (overlaps.isNotEmpty) {
        final a = periods.firstWhere((p) => p.id == overlaps.first.$1),
            b = periods.firstWhere((p) => p.id == overlaps.first.$2);
        throw StateError('${a.label} 和 ${b.label} 时间重叠，请调整后保存');
      }
      for (var i = 1; i < periods.length; i++) {
        if (periods[i].startMinute < periods[i - 1].startMinute) {
          throw StateError(
            '${periods[i - 1].label} 与 ${periods[i].label} 的排列和时间顺序不一致，请调整排列或起止时间',
          );
        }
      }
      setState(() => _saving = true);
      await widget.onConfirm(periods);
    } catch (error) {
      if (mounted) showP2Error(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggleSession(_SchoolSession session, bool value) async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!value && session.slots.isNotEmpty) {
      final proceed = await showP2Dialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('关闭${session.name}'),
          content: Text(
            '保存后会移除该部分的课时。已关联课程的课时不能直接删除，请先调整相应课程安排。确认关闭${session.name}吗？',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('保留'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('关闭'),
            ),
          ],
        ),
      );
      if (!mounted || proceed != true) return;
    }
    setState(() {
      session.enabled = value;
      if (value && session.count.text.trim() == '0') session.count.text = '1';
      _handEdited = true;
    });
  }

  Widget _parameters(_SchoolSession session) => P2FormSection(
    key: Key('p2-setup-${session.keyName}-card'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (session.optional)
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile.adaptive(
              key: Key('setup-${session.keyName}-enabled'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                session.name,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: const Text(
                '可选 · 开启后设置时间并生成预览',
                style: TextStyle(fontSize: 12),
              ),
              value: session.enabled,
              onChanged: _saving
                  ? null
                  : (value) => _toggleSession(session, value),
            ),
          )
        else
          Text(
            session.name,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        P2Reveal(
          open: session.enabled,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              P2ClockField(
                label: '${session.name}第一节开始',
                value: session.firstStart,
                onChanged: (value) =>
                    setState(() => session.firstStart = value),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final fields = [
                    _numberField(
                      session.lesson,
                      '课时分钟',
                      'setup-${session.keyName}-lesson',
                    ),
                    _numberField(
                      session.rest,
                      '课间分钟',
                      'setup-${session.keyName}-break',
                    ),
                    _numberField(
                      session.count,
                      '课时数',
                      'setup-${session.keyName}-count',
                    ),
                  ];
                  if (constraints.maxWidth <
                      320 * (MediaQuery.textScalerOf(context).scale(14) / 14)) {
                    return Column(
                      children: [
                        for (var i = 0; i < fields.length; i++)
                          Padding(
                            padding: EdgeInsets.only(
                              bottom: i == fields.length - 1 ? 0 : 10,
                            ),
                            child: fields[i],
                          ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      for (var i = 0; i < fields.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(child: fields[i]),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 0),
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.onboarding) const P2SetupProgress(step: 2),
              const P2PageIntro(
                eyebrow: 'SCHOOL DAY · 作息设置',
                title: '建立学校作息',
                description:
                    '按学校校历或课表填写各部分的课程时间与课间长度。早读和晚自习按需开启，生成预览后请校对每节课的起止时间。',
              ),
              const SizedBox(height: 18),
              if (widget.calendarSettings != null) ...[
                P2FormSection(child: widget.calendarSettings!),
                const SizedBox(height: 16),
              ],
              for (final session in _allSessions) ...[
                _parameters(session),
                const SizedBox(height: 14),
              ],
              const SizedBox(height: 12),
              const Text(
                '课时数填 0 表示该部分没有课。各部分按你选择的分组保留，不以12:00限制上午课程；休息由起止时间自然留出。',
                style: TextStyle(fontSize: 12, height: 1.5),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                key: const Key('generate-periods'),
                onPressed: _saving ? null : _generate,
                icon: const Icon(Icons.auto_awesome_rounded),
                label: const Text('批量生成预览'),
              ),
              const SizedBox(height: 18),
              if (_drafts.isNotEmpty)
                Text(
                  '已生成 ${_drafts.length} 节课，可点开任一课时精确调整；长按手柄可排序。',
                  style: const TextStyle(fontSize: 12, height: 1.5),
                ),
            ],
          ),
        ),
      ),
      for (final session in _sessions) ...[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
          sliver: SliverToBoxAdapter(
            child: Text(
              '${session.name}课时预览 · ${session.slots.length} 节',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          sliver: SliverReorderableList(
            itemCount: session.slots.length,
            itemBuilder: (context, i) => _slotRow(session, i),
            onReorderItem: (oldIndex, newIndex) =>
                _reorder(session, oldIndex, newIndex),
            onReorderStart: (_) => FocusScope.of(context).unfocus(),
            proxyDecorator: _dragProxy,
          ),
        ),
        SliverToBoxAdapter(
          child: TextButton.icon(
            key: Key('add-${session.keyName}-slot'),
            onPressed: _saving ? null : () => _add(session),
            icon: const Icon(Icons.add_rounded),
            label: Text('添加${session.name}课时'),
          ),
        ),
      ],
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 36),
        sliver: SliverToBoxAdapter(
          child: FilledButton(
            key: const Key('confirm-periods'),
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '保存中…' : widget.confirmLabel),
          ),
        ),
      ),
    ],
  );

  Widget _numberField(
    TextEditingController controller,
    String label,
    String keyName,
  ) => TextField(
    key: Key(keyName),
    controller: controller,
    enabled: !_saving,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
    ),
  );

  String _automaticLabel(_SchoolSession session, int index) {
    if (session.optional) {
      return session.slots.length == 1
          ? session.name
          : '${session.name} ${index + 1}';
    }
    var count = 0;
    for (final group in _sessions) {
      if (group == session) break;
      if (!group.optional) count += group.slots.length;
    }
    return '第 ${count + index + 1} 节';
  }

  Widget _slotRow(_SchoolSession session, int i) => Padding(
    key: Key('slot-order-${session.slots[i].id}'),
    padding: const EdgeInsets.only(bottom: 10),
    child: P2FormSection(
      key: Key('slot-${session.slots[i].id}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextButton(
                  key: Key('slot-expand-${session.slots[i].id}'),
                  style: TextButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    minimumSize: const Size(0, 64),
                  ),
                  onPressed: () => setState(() {
                    final id = session.slots[i].id;
                    if (!_expandedSlots.add(id)) _expandedSlots.remove(id);
                  }),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _automaticLabel(session, i),
                        key: Key('slot-label-${session.slots[i].id}'),
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${formatClock(session.slots[i].start)}–${formatClock(session.slots[i].end)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: '删除课时',
                onPressed: _saving
                    ? null
                    : () => setState(() {
                        session.slots.removeAt(i);
                        _handEdited = true;
                      }),
                icon: const Icon(Icons.delete_outline_rounded, size: 21),
              ),
              ReorderableDragStartListener(
                key: Key('slot-drag-${session.slots[i].id}'),
                index: i,
                enabled: !_saving,
                child: Semantics(
                  label: '拖动 ${_automaticLabel(session, i)} 调整顺序',
                  child: const SizedBox(
                    width: 48,
                    height: 48,
                    child: ColoredBox(
                      color: Colors.transparent,
                      child: Icon(Icons.drag_handle_rounded),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_expandedSlots.contains(session.slots[i].id)) ...[
            const SizedBox(height: 6),
            LayoutBuilder(
              builder: (context, constraints) {
                final start = P2ClockField(
                  key: Key('start-${session.slots[i].id}'),
                  label: '开始',
                  value: session.slots[i].start,
                  onChanged: (value) =>
                      _replace(session, i, session.slots[i].copy(start: value)),
                );
                final end = P2ClockField(
                  key: Key('end-${session.slots[i].id}'),
                  label: '结束',
                  allowEndOfDay: true,
                  value: session.slots[i].end,
                  onChanged: (value) =>
                      _replace(session, i, session.slots[i].copy(end: value)),
                );
                final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
                if (constraints.maxWidth < 420 * scale) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [start, const SizedBox(height: 12), end],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: start),
                    const SizedBox(width: 12),
                    Expanded(child: end),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    ),
  );
}
