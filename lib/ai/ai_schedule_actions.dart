import 'dart:convert';

import '../domain/calendar.dart';
import '../domain/models.dart';
import '../domain/occurrence_resolver.dart';
import '../domain/schedule_editing.dart';

class AiActionException implements Exception {
  const AiActionException(this.message);
  final String message;
  @override
  String toString() => message;
}

class AiChangeItem {
  const AiChangeItem(this.title, this.before, this.after);
  final String title, before, after;
  Map<String, dynamic> toJson() => {
    'title': title,
    'before': before,
    'after': after,
  };
  factory AiChangeItem.fromJson(Map<String, dynamic> j) => AiChangeItem(
    j['title'] as String,
    j['before'] as String,
    j['after'] as String,
  );
}

class AiScheduleDraft {
  const AiScheduleDraft(
    this.snapshot,
    this.items,
    this.scopes,
    this.requiresConfirmation,
  );
  final ScheduleSnapshot snapshot;
  final List<AiChangeItem> items;
  final Set<String> scopes;
  final bool requiresConfirmation;
}

/// Data only. Confirmation is enforced by the host, never by model arguments.
class AiScheduleProposal {
  AiScheduleProposal({
    required this.id,
    required this.timetableId,
    required this.revision,
    required this.operations,
    required this.items,
    required this.createdMillis,
    this.undoId,
    this.state = 'pending',
  });
  String state;
  final String id, timetableId;
  final int revision, createdMillis;
  final String? undoId;
  final List<Map<String, dynamic>> operations;
  final List<AiChangeItem> items;
  String get request => jsonEncode({'operations': operations, 'undo': undoId});
  Map<String, dynamic> toJson() => {
    'id': id,
    'timetable': timetableId,
    'revision': revision,
    'operations': operations,
    'items': items.map((e) => e.toJson()).toList(),
    'created': createdMillis,
    'undo': undoId,
    'state': state,
  };
  factory AiScheduleProposal.fromJson(Map<String, dynamic> j) =>
      AiScheduleProposal(
        id: j['id'] as String,
        timetableId: j['timetable'] as String,
        revision: j['revision'] as int,
        operations: (j['operations'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList(),
        items: (j['items'] as List)
            .map(
              (e) => AiChangeItem.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList(),
        createdMillis: j['created'] as int,
        undoId: j['undo'] as String?,
        state: j['state'] as String? ?? 'pending',
      );
}

enum AiSchedulePermission { readOnly, confirm, automatic }

/// Pure, bounded editing API. Only the final coherent batch is conflict checked.
class AiScheduleActions {
  static const maxOperations = 8;
  static const fields = <String, Set<String>>{
    'add_meeting': {
      'course_id',
      'course_name',
      'teacher',
      'room',
      'weekday',
      'slot_id',
      'start',
      'end',
      'weeks',
    },
    'update_course': {'course_id', 'name', 'short_name', 'teacher', 'room'},
    'update_meeting': {
      'rule_id',
      'weekday',
      'slot_id',
      'start',
      'end',
      'weeks',
      'from_week',
      'teacher',
      'room',
    },
    'remove_meeting': {'rule_id'},
    'cancel_occurrence': {'origin'},
    'reschedule_occurrence': {
      'origin',
      'date',
      'slot_id',
      'start',
      'end',
      'teacher',
      'room',
    },
    'add_makeup': {
      'course_id',
      'course_name',
      'date',
      'slot_id',
      'start',
      'end',
      'teacher',
      'room',
    },
  };

  static AiScheduleDraft preview(
    ScheduleSnapshot current,
    List<Map<String, dynamic>> operations,
    String requestId,
  ) {
    if (current.term == null) throw const AiActionException('请先完成学期与学校作息设置。');
    if (operations.isEmpty || operations.length > maxOperations) {
      throw const AiActionException('每份方案需要 1–8 项修改。');
    }
    if (jsonEncode(operations).length > 16000) {
      throw const AiActionException('修改方案过长，请分批处理。');
    }
    var draft = current;
    final items = <AiChangeItem>[];
    final scopes = <String>{};
    var confirmation = operations.length > 3;
    for (var index = 0; index < operations.length; index++) {
      final op = operations[index];
      final type = op['type'];
      final allowed = fields[type];
      if (allowed == null ||
          op.keys.any((k) => k != 'type' && !allowed.contains(k))) {
        throw const AiActionException('修改类型或字段未授权。');
      }
      String id(String kind) => 'agent-$requestId-$kind-$index';
      String requiredText(String key) => _required(op, key);
      String? value(String key) => _optional(op, key);
      Course course() {
        if (op.containsKey('course_id')) {
          final found = draft.courses
              .where((c) => c.id == requiredText('course_id'))
              .toList();
          if (found.length != 1) {
            throw const AiActionException('课程不存在，请先查询课程目录。');
          }
          if (op.containsKey('course_name')) {
            throw const AiActionException('已有课程请只提供课程 ID。');
          }
          return found.single;
        }
        final name = requiredText('course_name');
        final matches = draft.courses.where((c) => c.fullName == name).toList();
        if (matches.length > 1) {
          throw const AiActionException('存在同名课程，请查询并使用准确的课程 ID。');
        }
        if (matches.isNotEmpty) return matches.single;
        final c = Course(
          id: id('course'),
          fullName: name,
          teacher: value('teacher'),
          room: value('room'),
        );
        draft = _copy(draft, courses: [...draft.courses, c]);
        return c;
      }

      PeriodSlot slot() {
        final found = draft.periods
            .where((p) => p.id == requiredText('slot_id'))
            .toList();
        if (found.length != 1) {
          throw const AiActionException('课时不存在，请先查询学校作息目录。');
        }
        return found.single;
      }

      (int, int) time() {
        if (op.containsKey('slot_id')) {
          if (op.containsKey('start') || op.containsKey('end')) {
            throw const AiActionException('请选择课时或明确起止时间，不能同时提供。');
          }
          final p = slot();
          return (p.startMinute, p.endMinute);
        }
        final a = parseClock(requiredText('start')),
            b = parseClock(requiredText('end'));
        TimeRange(a, b);
        return (a, b);
      }

      CalendarDate date() => CalendarDate.parse(requiredText('date'));
      MeetingRule rule() {
        final r = draft.rules
            .where((r) => r.id == requiredText('rule_id'))
            .toList();
        if (r.length != 1) throw const AiActionException('上课安排不存在，请先查询安排目录。');
        return r.single;
      }

      switch (type) {
        case 'add_meeting':
          final c = course();
          // Legacy contract: slot_id. University free time: start + end.
          final explicit = !op.containsKey('slot_id');
          final (startMinute, endMinute) = time();
          final r = MeetingRule(
            id: id('rule'),
            courseId: c.id,
            weekday: _integer(op, 'weekday', 1, 7),
            slotId: explicit ? null : slot().id,
            startMinute: explicit ? startMinute : null,
            endMinute: explicit ? endMinute : null,
            weeks: _weeks(op, draft.term!.totalWeeks),
            teacherOverride: value('teacher'),
            roomOverride: value('room'),
          );
          draft = _copy(draft, rules: [...draft.rules, r]);
          items.add(
            AiChangeItem('新增 ${c.fullName}', '无此安排', _meeting(draft, r)),
          );
          scopes.add('add');
        case 'update_course':
          final c = course();
          if (op.length <= 2) throw const AiActionException('请说明需要修改的课程信息。');
          final next = Course(
            id: c.id,
            fullName: op.containsKey('name')
                ? requiredText('name')
                : c.fullName,
            shortName: op.containsKey('short_name')
                ? value('short_name')
                : c.shortName,
            teacher: op.containsKey('teacher') ? value('teacher') : c.teacher,
            room: op.containsKey('room') ? value('room') : c.room,
            colorValue: c.colorValue,
            iconKey: c.iconKey,
          );
          draft = _copy(
            draft,
            courses: [
              for (final old in draft.courses)
                if (old.id == c.id) next else old,
            ],
          );
          items.add(
            AiChangeItem(
              '课程默认信息 · ${c.fullName}',
              _course(c),
              '${_course(next)}\n影响此课程的默认信息及未单独覆盖的课次',
            ),
          );
          scopes.add('course');
        case 'update_meeting':
          final r = rule();
          if (op.length <= 2) throw const AiActionException('请说明需要修改的安排。');
          final from = op.containsKey('from_week')
              ? _integer(op, 'from_week', 1, draft.term!.totalWeeks)
              : 1;
          final before = r.weeks
              .weeksThrough(draft.term!.totalWeeks)
              .where((w) => w < from)
              .toSet();
          final future = r.weeks
              .weeksThrough(draft.term!.totalWeeks)
              .where((w) => w >= from)
              .toSet();
          if (future.isEmpty) throw const AiActionException('指定周次以后没有这条课程安排。');
          final weeks = op.containsKey('weeks')
              ? _weeks(op, draft.term!.totalWeeks)
              : WeekPattern.custom(future);
          if (weeks.weeksThrough(draft.term!.totalWeeks).any((w) => w < from)) {
            throw const AiActionException('新周次不能早于指定开始周。');
          }
          if (before.isNotEmpty &&
              draft.changes.any(
                (c) =>
                    c.ruleId == r.id &&
                    (draft.term!.weekOf(c.originalDate) ?? 0) >= from,
              )) {
            throw const AiActionException('后续安排已有单次调停课。请先手动处理这些变动，再调整后续安排。');
          }
          final changesTime =
              op.containsKey('slot_id') ||
              op.containsKey('start') ||
              op.containsKey('end');
          final (startMinute, endMinute) = changesTime ? time() : (0, 0);
          final bySlot = op.containsKey('slot_id');
          final next = MeetingRule(
            id: before.isEmpty ? r.id : id('future'),
            courseId: r.courseId,
            weekday: op.containsKey('weekday')
                ? _integer(op, 'weekday', 1, 7)
                : r.weekday,
            slotId: !changesTime
                ? r.slotId
                : bySlot
                ? slot().id
                : null,
            startMinute: !changesTime
                ? r.startMinute
                : bySlot
                ? null
                : startMinute,
            endMinute: !changesTime
                ? r.endMinute
                : bySlot
                ? null
                : endMinute,
            weeks: weeks,
            teacherOverride: op.containsKey('teacher')
                ? value('teacher')
                : r.teacherOverride,
            roomOverride: op.containsKey('room')
                ? value('room')
                : r.roomOverride,
          );
          draft = _copy(
            draft,
            rules: [
              for (final old in draft.rules)
                if (old.id != r.id)
                  old
                else if (before.isNotEmpty)
                  r.copyWith(weeks: WeekPattern.custom(before)),
              next,
            ],
          );
          items.add(
            AiChangeItem(
              '调整上课安排${from > 1 ? ' · 从第$from周起' : ''}',
              _meeting(
                current.rules.any((e) => e.id == r.id) ? current : draft,
                r,
              ),
              _meeting(draft, next),
            ),
          );
          confirmation = true;
          scopes.add('arrangement');
        case 'remove_meeting':
          final r = rule();
          final description = _meeting(draft, r);
          draft = _copy(
            draft,
            rules: draft.rules.where((e) => e.id != r.id).toList(),
            changes: draft.changes.where((e) => e.ruleId != r.id).toList(),
          );
          items.add(
            AiChangeItem('删除整条上课安排', description, '删除此安排及其关联单次变动，独立补课保留'),
          );
          confirmation = true;
          scopes.add('delete');
        case 'cancel_occurrence':
        case 'reschedule_occurrence':
          final origin = requiredText('origin');
          final rows = OccurrenceResolver(draft)
              .allOccurrences()
              .where((o) => o.originId == origin)
              .toList();
          if (rows.length != 1) {
            throw const AiActionException('无法定位这一次课程，请按实际日期重新查询，或检查是否已经停课。');
          }
          final row = rows.single;
          final old = draft.effectiveChanges[origin];
          if (type == 'cancel_occurrence') {
            if (row.ruleId == null) {
              draft = _copy(
                draft,
                additions: draft.additions
                    .where((a) => a.id != origin)
                    .toList(),
              );
            } else {
              final original = CalendarDate.parse(
                origin.substring(origin.lastIndexOf('@') + 1),
              );
              draft = _putChange(
                draft,
                OccurrenceChange.cancel(
                  ruleId: row.ruleId!,
                  originalDate: original,
                  revision: (old?.revision ?? 0) + 1,
                ),
              );
            }
            items.add(
              AiChangeItem(
                '仅本次停课 · ${row.title}',
                _occurrence(row),
                '取消 ${row.actualDate.iso} 这一次课程，其他周不变',
              ),
            );
          } else {
            if (op.length <= 2) throw const AiActionException('请说明新的日期、时间或地点。');
            final actual = op.containsKey('date') ? date() : row.actualDate;
            final (a, b) =
                op.containsKey('slot_id') ||
                    op.containsKey('start') ||
                    op.containsKey('end')
                ? time()
                : (row.startMinute, row.endMinute);
            final teacher = op.containsKey('teacher')
                ? value('teacher')
                : old?.teacherOverride;
            final room = op.containsKey('room')
                ? value('room')
                : old?.roomOverride;
            if (row.ruleId == null) {
              final previous = draft.additions.singleWhere(
                (a) => a.id == origin,
              );
              final next = AddedOccurrence(
                id: origin,
                courseId: row.courseId,
                actualDate: actual,
                startMinute: a,
                endMinute: b,
                teacherOverride: op.containsKey('teacher')
                    ? teacher
                    : previous.teacherOverride,
                roomOverride: op.containsKey('room')
                    ? room
                    : previous.roomOverride,
              );
              draft = _copy(
                draft,
                additions: [
                  for (final item in draft.additions)
                    if (item.id == origin) next else item,
                ],
              );
            } else {
              final original = CalendarDate.parse(
                origin.substring(origin.lastIndexOf('@') + 1),
              );
              draft = _putChange(
                draft,
                OccurrenceChange.replace(
                  ruleId: row.ruleId!,
                  originalDate: original,
                  revision: (old?.revision ?? 0) + 1,
                  actualDate: actual,
                  startMinute: a,
                  endMinute: b,
                  teacherOverride: teacher,
                  roomOverride: room,
                ),
              );
            }
            final after = OccurrenceResolver(draft)
                .allOccurrences()
                .singleWhere((o) => o.originId == origin);
            items.add(
              AiChangeItem(
                '仅本次调整 · ${row.title}',
                _occurrence(row),
                '${_occurrence(after)}\n其他周不变',
              ),
            );
          }
          scopes.add('single');
        case 'add_makeup':
          final c = course();
          final (a, b) = time();
          final actual = date();
          final addition = AddedOccurrence(
            id: id('makeup'),
            courseId: c.id,
            actualDate: actual,
            startMinute: a,
            endMinute: b,
            teacherOverride: value('teacher'),
            roomOverride: value('room'),
          );
          draft = _copy(draft, additions: [...draft.additions, addition]);
          items.add(
            AiChangeItem(
              '新增单次补课 · ${c.fullName}',
              '无此补课',
              '${actual.iso} ${formatClock(a)}–${formatClock(b)} · ${addition.roomOverride ?? c.room ?? '地点未填写'} · ${addition.teacherOverride ?? c.teacher ?? '教师未填写'}',
            ),
          );
          scopes.add('add');
      }
    }
    try {
      draft = ScheduleEditing.appendMeetings(draft, courses: [], rules: []);
    } on ScheduleConflictException catch (e) {
      final c = e.conflicts.first;
      throw AiActionException(
        '${c.actualDate.iso} ${c.first.title} 与 ${c.second.title} 时间冲突，请调整方案。',
      );
    } catch (_) {
      throw const AiActionException('新安排与现有周次或单次变动不兼容，未修改课表。');
    }
    return AiScheduleDraft(
      draft,
      List.unmodifiable(items),
      Set.unmodifiable(scopes),
      confirmation,
    );
  }

  static String _required(Map<String, dynamic> op, String key) {
    final value = _optional(op, key);
    if (value == null) throw AiActionException('缺少有效参数：$key');
    return value;
  }

  static String? _optional(Map<String, dynamic> op, String key) {
    final v = op[key];
    if (v == null) return null;
    if (v is! String ||
        v.length > 200 ||
        v.contains('\u0000') ||
        v.contains('\n')) {
      throw AiActionException('参数 $key 不是有效的短文本。');
    }
    return v.trim().isEmpty ? null : v.trim();
  }

  static int _integer(Map<String, dynamic> op, String key, int min, int max) {
    final n = op[key];
    if (n is! int || n < min || n > max) {
      throw AiActionException('参数 $key 超出允许范围。');
    }
    return n;
  }

  static WeekPattern _weeks(Map<String, dynamic> op, int total) {
    final w = op['weeks'];
    if (w is! List ||
        w.isEmpty ||
        w.length > 60 ||
        w.any((e) => e is! int || e < 1 || e > total)) {
      throw const AiActionException('请提供校历范围内明确的教学周列表。');
    }
    return WeekPattern.custom(w.cast<int>().toSet());
  }

  static ScheduleSnapshot rebase(ScheduleSnapshot s, int revision) =>
      ScheduleSnapshot(
        term: s.term,
        periods: s.periods,
        courses: s.courses,
        rules: s.rules,
        changes: s.changes,
        additions: s.additions,
        revision: revision,
      );
  static ScheduleSnapshot _copy(
    ScheduleSnapshot s, {
    List<Course>? courses,
    List<MeetingRule>? rules,
    List<OccurrenceChange>? changes,
    List<AddedOccurrence>? additions,
  }) => ScheduleSnapshot(
    term: s.term,
    periods: s.periods,
    courses: courses ?? s.courses,
    rules: rules ?? s.rules,
    changes: changes ?? s.changes,
    additions: additions ?? s.additions,
    revision: s.revision,
  );
  static ScheduleSnapshot _putChange(ScheduleSnapshot s, OccurrenceChange c) =>
      _copy(
        s,
        changes: [
          for (final old in s.changes)
            if (old.originId != c.originId) old,
          c,
        ],
      );
  static String _course(Course c) =>
      '${c.fullName} · 教师 ${c.teacher ?? '未填写'} · 地点 ${c.room ?? '未填写'}${c.shortName == null ? '' : ' · 简称 ${c.shortName}'}';
  static String _meeting(ScheduleSnapshot s, MeetingRule r) {
    final c = s.courses.singleWhere((c) => c.id == r.courseId);
    final periods = {for (final p in s.periods) p.id: p};
    final t = r.timeWith(periods)!;
    final label = r.hasExplicitTime ? '自定义时间' : periods[r.slotId]!.label;
    return '${c.fullName} · 周${'一二三四五六日'[r.weekday - 1]} $label ${formatClock(t.startMinute)}–${formatClock(t.endMinute)}\n教学周 ${r.weeks.weeksThrough(s.term!.totalWeeks).join('、')} · ${r.roomOverride ?? c.room ?? '地点未填写'} · ${r.teacherOverride ?? c.teacher ?? '教师未填写'}';
  }

  static String _occurrence(ResolvedOccurrence r) =>
      '${r.actualDate.iso} ${formatClock(r.startMinute)}–${formatClock(r.endMinute)} · ${r.room ?? '地点未填写'} · ${r.teacher ?? '教师未填写'}';
}
