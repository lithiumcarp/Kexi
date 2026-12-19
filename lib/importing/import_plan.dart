import 'dart:convert';

import '../domain/calendar.dart';
import '../domain/csv_import.dart';
import '../domain/models.dart';
import '../domain/occurrence_resolver.dart';
import 'import_document.dart';

class PlannedImportRow {
  PlannedImportRow(this.input);
  final SmartImportRow input;
  final List<String> issues = [];
  bool duplicate = false, canUpdate = false, updated = false;
  String? previousDescription;
  final List<String> ruleIds = [], additionIds = [];
}

class SmartImportPlan {
  SmartImportPlan({
    required this.draft,
    required this.rows,
    this.provenance = const [],
    this.addedCourses = 0,
    this.addedMeetings = 0,
    this.updatedRows = 0,
    this.reusedCourses = const [],
  });
  final ScheduleSnapshot draft;
  final List<PlannedImportRow> rows;
  final List<Map<String, dynamic>> provenance;
  final int addedCourses, addedMeetings, updatedRows;
  final List<Course> reusedCourses;
  bool get canCommit =>
      (addedMeetings > 0 || updatedRows > 0) &&
      rows.where((r) => r.input.included).every((r) => r.issues.isEmpty);
}

/// Plans a complete preview without mutating the repository or source rows.
class SmartImportPlanner {
  static const maxExpandedOccurrences = 5000;
  static const maxNewRules = 500;
  static const _colors = [
    0xFFE6F0FF,
    0xFFE9F6EE,
    0xFFF0EBFF,
    0xFFFFF1E8,
    0xFFE8F5F9,
    0xFFFFEDF2,
  ];

  static SmartImportPlan plan({
    required ScheduleSnapshot current,
    required List<SmartImportRow> rows,
    required TeachingTerm term,
    required List<PeriodSlot> periods,
    required String Function(String) newId,
    List<Map<String, dynamic>> previous = const [],
    Set<int> updateRows = const {},
  }) {
    final results = rows.map(PlannedImportRow.new).toList();
    final courses = [...current.courses];
    final rules = [...current.rules];
    final additions = [...current.additions];
    final provenance = <Map<String, dynamic>>[];
    final reused = <String, Course>{};
    final affectedRules = <String, Set<PlannedImportRow>>{};
    final affectedAdditions = <String, Set<PlannedImportRow>>{};
    var addedMeetings = 0, updatedRows = 0, expanded = 0;

    ScheduleSnapshot snapshot() => ScheduleSnapshot(
      term: term,
      periods: periods,
      courses: courses,
      rules: rules,
      changes: current.changes,
      additions: additions,
      revision: current.revision,
    );

    try {
      if (rows.length > CsvImport.maxRows) {
        throw const FormatException('最多导入500行，请拆分文件');
      }
      // A changed confirmed configuration must still support every existing rule.
      snapshot().validate();
    } catch (error) {
      for (final result in results.where((r) => r.input.included)) {
        result.issues.add('校历或作息无效：${_message(error)}');
      }
      return SmartImportPlan(draft: current, rows: results);
    }

    final history = _liveHistory(previous, current);
    for (var index = 0; index < results.length; index++) {
      final result = results[index], input = result.input;
      if (!input.included) continue;
      try {
        if (input.issues.isNotEmpty) {
          result.issues.addAll(input.issues);
          continue;
        }
        final row = input.course;
        if (row.sourceError != null) throw FormatException(row.sourceError!);
        if (row.name.trim().isEmpty || row.name.runes.length > 160) {
          throw const FormatException('课程名称必填，且不超过160字');
        }
        if ([
          row.weekday,
          row.periods,
          row.weeks,
          row.teacher,
          row.room,
        ].any((s) => s.runes.length > 512)) {
          throw const FormatException('单个字段超过512字，请精简后重新导入');
        }
        final parsed = _Arrangement.parse(input, term, periods);
        if (expanded + parsed.occurrenceCount > maxExpandedOccurrences) {
          throw const FormatException('展开后的课次最多5000条，请拆分文件或缩小周次范围');
        }
        final matches = courses
            .where((c) => _normalized(c.fullName) == _normalized(row.name))
            .toList();
        Course course;
        if (row.reuseCourseId != null) {
          final selected = matches.where((c) => c.id == row.reuseCourseId);
          if (selected.length != 1) {
            throw const FormatException('已选择的课程不再匹配，请重新选择');
          }
          course = selected.single;
        } else if (matches.length > 1) {
          throw const FormatException('存在多门同名课程，请选择要复用的课程');
        } else if (matches.isNotEmpty) {
          course = matches.single;
        } else {
          course = Course(
            id: newId('course'),
            fullName: row.name.trim(),
            teacher: _optional(row.teacher),
            room: _optional(row.room),
            colorValue: _colors[courses.length % _colors.length],
          );
        }
        final key = input.sourceKey;
        final stableKey = key.isNotEmpty && !key.startsWith('content:');
        final sourceMatches = stableKey
            ? history.where((p) => p['sourceKey'] == key).toList()
            : <Map<String, dynamic>>[];
        final candidateRecords = sourceMatches.isNotEmpty
            ? sourceMatches
            : history.where((p) => p['identity'] == parsed.identity);
        // History can contain several imports of the same arrangement. Their
        // old identities remain useful, but they are one update candidate.
        final candidatesByTarget = <String, Map<String, dynamic>>{};
        for (final candidate in candidateRecords) {
          candidatesByTarget[_targetKey(candidate)] = candidate;
        }
        final candidates = candidatesByTarget.values.toList();
        final teacher = input.exactDetails
            ? row.teacher.trim()
            : _optional(row.teacher) ?? course.teacher;
        final room = input.exactDetails
            ? row.room.trim()
            : _optional(row.room) ?? course.room;
        final exactRules = <MeetingRule>[];
        final exactAdditions = <AddedOccurrence>[];
        for (final slot in parsed.slots.where((_) => !parsed.isDated)) {
          final matches = rules.where(
            (r) =>
                r.courseId == course.id &&
                r.weekday == parsed.weekday &&
                r.slotId == slot.id &&
                _sameWeeks(r.weeks, parsed.pattern!, term.totalWeeks) &&
                (r.teacherOverride ?? course.teacher) == teacher &&
                (r.roomOverride ?? course.room) == room,
          );
          if (matches.isNotEmpty) exactRules.add(matches.first);
        }
        for (final time in parsed.times) {
          final matches = additions.where(
            (a) =>
                a.courseId == course.id &&
                _sameTime(a, time) &&
                (a.teacherOverride ?? course.teacher) == teacher &&
                (a.roomOverride ?? course.room) == room,
          );
          if (matches.isNotEmpty) exactAdditions.add(matches.first);
        }
        if (exactRules.length == parsed.ruleCount &&
            exactAdditions.length == parsed.times.length) {
          result.duplicate = true;
          result.ruleIds.addAll(exactRules.map((r) => r.id));
          result.additionIds.addAll(exactAdditions.map((a) => a.id));
          provenance.add(_record(input, parsed, result));
          continue;
        }
        Map<String, dynamic>? old;
        if (candidates.isNotEmpty) {
          result.canUpdate = true;
          result.previousDescription = candidates
              .map((p) => p['description'] as String? ?? '已有导入安排')
              .join('\n');
          if (candidates.length != 1) {
            throw const FormatException('存在多条可能更新的旧安排，请核对来源并排除歧义');
          }
          old = candidates.single;
          if (!updateRows.contains(index)) {
            throw const FormatException('可能更新已有安排，请明确选择更新或排除该行');
          }
        }
        final oldRuleIds = old == null ? <String>[] : _ids(old['ruleIds']);
        final oldAdditionIds = old == null
            ? <String>[]
            : _ids(old['additionIds']);
        if (old != null &&
            results
                .take(index)
                .any(
                  (r) =>
                      r.ruleIds.any(oldRuleIds.contains) ||
                      r.additionIds.any(oldAdditionIds.contains),
                )) {
          throw const FormatException('同一旧安排被文件中的多行重复引用，请核对后保留明确的一行');
        }
        final oldRules = rules.where((r) => oldRuleIds.contains(r.id)).toList();
        final oldAdditions = additions
            .where((a) => oldAdditionIds.contains(a.id))
            .toList();
        final stagedRules = <MeetingRule>[];
        final stagedAdditions = <AddedOccurrence>[];
        final retainedRules = old == null
            ? exactRules.map((r) => r.id).toSet()
            : <String>{};
        final retainedAdditions = old == null
            ? exactAdditions.map((a) => a.id).toSet()
            : <String>{};
        for (final slot in parsed.slots.where((_) => !parsed.isDated)) {
          if (old == null && exactRules.any((r) => r.slotId == slot.id)) {
            continue;
          }
          final sameSlot = oldRules.where((r) => r.slotId == slot.id);
          if (sameSlot.length > 1) {
            throw const FormatException('旧安排的节次对应不唯一，请核对后重新导入');
          }
          // Stable IDs keep existing single-instance changes attached.
          stagedRules.add(
            MeetingRule(
              id: sameSlot.isEmpty ? newId('rule') : sameSlot.single.id,
              courseId: course.id,
              weekday: parsed.weekday,
              slotId: slot.id,
              weeks: parsed.pattern!,
              teacherOverride: teacher == course.teacher ? null : teacher,
              roomOverride: room == course.room ? null : room,
            ),
          );
        }
        for (final time in parsed.times) {
          if (old == null && exactAdditions.any((a) => _sameTime(a, time))) {
            continue;
          }
          final sameDate = oldAdditions.where((a) => a.actualDate == time.date);
          final sameTime = sameDate.where((a) => _sameTime(a, time));
          String? oldId;
          if (sameTime.length == 1) {
            oldId = sameTime.single.id;
          } else if (sameDate.length == 1) {
            oldId = sameDate.single.id;
          } else if (oldAdditions.length == 1 && parsed.times.length == 1) {
            oldId = oldAdditions.single.id;
          } else if (sameDate.length > 1) {
            throw const FormatException('旧课次的日期对应不唯一，请核对后重新导入');
          }
          stagedAdditions.add(
            AddedOccurrence(
              id: oldId ?? newId('added'),
              courseId: course.id,
              actualDate: time.date,
              startMinute: time.start,
              endMinute: time.end,
              teacherOverride: teacher == course.teacher ? null : teacher,
              roomOverride: room == course.room ? null : room,
            ),
          );
        }
        final nextRules = [
          ...rules.where((r) => !oldRuleIds.contains(r.id)),
          ...stagedRules,
        ];
        final nextAdditions = [
          ...additions.where((a) => !oldAdditionIds.contains(a.id)),
          ...stagedAdditions,
        ];
        if (nextRules
                .where((r) => !current.rules.any((o) => o.id == r.id))
                .length >
            maxNewRules) {
          throw const FormatException('新增安排最多500条，请拆分文件或缩小节次范围');
        }
        final nextCourses = [
          ...courses,
          if (!courses.any((c) => c.id == course.id)) course,
        ];
        try {
          ScheduleSnapshot(
            term: term,
            periods: periods,
            courses: nextCourses,
            rules: nextRules,
            additions: nextAdditions,
            changes: current.changes,
            revision: current.revision,
          ).validate();
        } catch (error) {
          if (old != null &&
              current.changes.any((c) => oldRuleIds.contains(c.ruleId))) {
            throw const FormatException('更新会使已有单次停课或调课失去原课次，请先核对这些变动');
          }
          rethrow;
        }
        // Publish a complete row only after all of its parts validate.
        courses
          ..clear()
          ..addAll(nextCourses);
        rules
          ..clear()
          ..addAll(nextRules);
        additions
          ..clear()
          ..addAll(nextAdditions);
        expanded += parsed.occurrenceCount;
        addedMeetings += stagedRules
            .where((r) => !oldRuleIds.contains(r.id))
            .length;
        addedMeetings += stagedAdditions
            .where((a) => !oldAdditionIds.contains(a.id))
            .length;
        if (old != null) {
          result.updated = true;
          updatedRows++;
        }
        result.ruleIds.addAll([
          ...retainedRules,
          ...stagedRules.map((r) => r.id),
        ]);
        result.additionIds.addAll([
          ...retainedAdditions,
          ...stagedAdditions.map((a) => a.id),
        ]);
        if (current.courses.any((c) => c.id == course.id)) {
          reused[course.id] = course;
        }
        for (final rule in stagedRules) {
          affectedRules.putIfAbsent(rule.id, () => {}).add(result);
        }
        for (final added in stagedAdditions) {
          affectedAdditions.putIfAbsent(added.id, () => {}).add(result);
        }
        provenance.add(_record(input, parsed, result));
      } catch (error) {
        result.issues.add(_message(error));
      }
    }
    final draft = snapshot();
    final pending = {
      ...affectedRules.values.expand((r) => r),
      ...affectedAdditions.values.expand((r) => r),
    };
    for (final conflict in OccurrenceResolver(draft).conflictSamples()) {
      if (pending.isEmpty) break;
      final affected = <PlannedImportRow>{};
      for (final occurrence in [conflict.first, conflict.second]) {
        affected.addAll(
          occurrence.ruleId == null
              ? affectedAdditions[occurrence.originId] ?? {}
              : affectedRules[occurrence.ruleId] ?? {},
        );
      }
      for (final result in affected) {
        final message =
            '课程冲突：${conflict.first.title}与${conflict.second.title}在${conflict.actualDate.iso}重叠';
        if (result.issues.length < 3 && !result.issues.contains(message)) {
          result.issues.add(message);
        }
        pending.remove(result);
      }
    }
    return SmartImportPlan(
      draft: draft,
      rows: results,
      provenance: provenance,
      addedCourses: courses.length - current.courses.length,
      addedMeetings: addedMeetings,
      updatedRows: updatedRows,
      reusedCourses: reused.values.toList(),
    );
  }

  static List<Map<String, dynamic>> _liveHistory(
    List<Map<String, dynamic>> previous,
    ScheduleSnapshot current,
  ) {
    final ruleIds = current.rules.map((r) => r.id).toSet();
    final additionIds = current.additions.map((a) => a.id).toSet();
    final live = <Map<String, dynamic>>[];
    for (final record in previous) {
      final rules = _ids(record['ruleIds']),
          additions = _ids(record['additionIds']);
      if (rules.isEmpty && additions.isEmpty) continue;
      if (!ruleIds.containsAll(rules) || !additionIds.containsAll(additions)) {
        continue;
      }
      live.add(record);
    }
    return live;
  }

  static String _targetKey(Map<String, dynamic> record) => jsonEncode([
    _ids(record['ruleIds'])..sort(),
    _ids(record['additionIds'])..sort(),
  ]);

  static List<String> _ids(dynamic value) =>
      value is List ? value.whereType<String>().toSet().toList() : [];

  static Map<String, dynamic> _record(
    SmartImportRow input,
    _Arrangement parsed,
    PlannedImportRow result,
  ) => {
    'sourceKey': input.sourceKey,
    'identity': parsed.identity,
    'signature': parsed.signature,
    'ruleIds': [...result.ruleIds],
    'additionIds': [...result.additionIds],
    'description': [
      input.course.name.trim(),
      if (input.date != null) input.date!.iso else '周${parsed.weekday}',
      if (parsed.pattern != null) input.course.weeks,
      if (input.startMinute != null)
        '${formatClock(input.startMinute!)}–${formatClock(input.endMinute!)}'
      else
        input.course.periods,
      input.course.teacher.trim(),
      input.course.room.trim(),
    ].where((s) => s.isNotEmpty).join(' · '),
  };
}

class _DatedTime {
  const _DatedTime(this.date, this.start, this.end);
  final CalendarDate date;
  final int start, end;
}

class _Arrangement {
  _Arrangement({
    required this.input,
    required this.weekday,
    required this.slots,
    required this.times,
    required this.pattern,
    required this.weeks,
  });
  final SmartImportRow input;
  final int weekday;
  final List<PeriodSlot> slots;
  final List<_DatedTime> times;
  final WeekPattern? pattern;
  final List<int> weeks;
  bool get isDated => input.date != null || input.startMinute != null;
  int get ruleCount => isDated ? 0 : slots.length;
  int get occurrenceCount =>
      isDated ? times.length : slots.length * weeks.length;
  String get identity => jsonEncode([
    _normalized(input.course.name),
    weekday,
    slots.map((s) => s.id).toList()..sort(),
    weeks,
    input.date?.iso,
  ]);
  String get signature => jsonEncode([
    identity,
    input.startMinute,
    input.endMinute,
    _normalized(input.course.teacher),
    _normalized(input.course.room),
  ]);

  static _Arrangement parse(
    SmartImportRow input,
    TeachingTerm term,
    List<PeriodSlot> periods,
  ) {
    final clock = input.startMinute != null || input.endMinute != null;
    if (clock && (input.startMinute == null || input.endMinute == null)) {
      throw const FormatException('请同时填写开始和结束时间');
    }
    if (clock &&
        (input.startMinute! < 0 ||
            input.startMinute! >= 1440 ||
            input.endMinute! > 1440 ||
            input.endMinute! <= input.startMinute!)) {
      throw const FormatException('上课时间须在当天内，且结束晚于开始');
    }
    final day = input.date?.weekday ?? CsvImport.weekday(input.course.weekday);
    // CsvImport normalizes ranges into a set. Reject an enormous source span
    // before allocating that set; even alternate weeks would exceed the cap.
    if (input.date == null) {
      final text = input.course.weeks
          .replaceAll(RegExp(r'\s'), '')
          .replaceAll(RegExp('[～~—–－至]'), '-');
      for (final range in RegExp(r'(\d+)-(\d+)').allMatches(text)) {
        final first = int.tryParse(range[1]!);
        final last = int.tryParse(range[2]!);
        if (first == null ||
            last == null ||
            last - first > SmartImportPlanner.maxExpandedOccurrences * 2) {
          throw const FormatException('展开后的课次最多5000条，请缩小周次范围');
        }
      }
    }
    final pattern = input.date == null
        ? CsvImport.weeks(input.course.weeks, term.totalWeeks)
        : null;
    final weeks =
        pattern
            ?.weeksThrough(term.totalWeeks)
            .take(SmartImportPlanner.maxExpandedOccurrences + 1)
            .toList() ??
        <int>[];
    if (weeks.length > SmartImportPlanner.maxExpandedOccurrences) {
      throw const FormatException('展开后的课次最多5000条，请缩小周次范围');
    }
    final slots = clock
        ? <PeriodSlot>[]
        : CsvImport.periods(input.course.periods, periods);
    if (!clock && slots.isEmpty) throw const FormatException('请填写节次或具体上课时间');
    final dates = input.date != null
        ? [input.date!]
        : clock
        ? weeks.map((w) => term.mondayOfWeek(w).addDays(day - 1)).toList()
        : <CalendarDate>[];
    final times = <_DatedTime>[];
    for (final date in dates) {
      if (clock) {
        times.add(_DatedTime(date, input.startMinute!, input.endMinute!));
      } else {
        for (final slot in slots) {
          times.add(_DatedTime(date, slot.startMinute, slot.endMinute));
        }
      }
    }
    return _Arrangement(
      input: input,
      weekday: day,
      slots: slots,
      times: times,
      pattern: pattern,
      weeks: weeks,
    );
  }
}

bool _sameTime(AddedOccurrence added, _DatedTime time) =>
    added.actualDate == time.date &&
    added.startMinute == time.start &&
    added.endMinute == time.end;
bool _sameWeeks(WeekPattern a, WeekPattern b, int total) =>
    a.weeksThrough(total).join(',') == b.weeksThrough(total).join(',');
String? _optional(String value) => value.trim().isEmpty ? null : value.trim();
String _normalized(String value) =>
    value.trim().replaceAll(RegExp(r'\s+'), ' ');
String _message(Object error) => error.toString().replaceFirst(
  RegExp(r'^(FormatException|Invalid argument\(s\)|Bad state):\s*'),
  '',
);
