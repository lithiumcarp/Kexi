import 'models.dart';
import 'occurrence_resolver.dart';
import 'period_naming.dart';

class CsvCourseRow {
  const CsvCourseRow({
    required this.line,
    required this.name,
    required this.weekday,
    required this.periods,
    required this.weeks,
    this.teacher = '',
    this.room = '',
    this.included = true,
    this.reuseCourseId,
    this.sourceError,
  });
  final int line;
  final String name, weekday, periods, weeks, teacher, room;
  final bool included;
  final String? reuseCourseId, sourceError;
  CsvCourseRow copyWith({
    String? name,
    String? weekday,
    String? periods,
    String? weeks,
    String? teacher,
    String? room,
    bool? included,
    String? reuseCourseId,
    bool clearReuseCourseId = false,
    bool clearSourceError = false,
  }) => CsvCourseRow(
    line: line,
    name: name ?? this.name,
    weekday: weekday ?? this.weekday,
    periods: periods ?? this.periods,
    weeks: weeks ?? this.weeks,
    teacher: teacher ?? this.teacher,
    room: room ?? this.room,
    included: included ?? this.included,
    reuseCourseId: clearReuseCourseId
        ? null
        : (reuseCourseId ?? this.reuseCourseId),
    sourceError: clearSourceError ? null : sourceError,
  );
}

class CsvRowResult {
  CsvRowResult(this.row);
  final CsvCourseRow row;
  final List<String> issues = [];
  final List<PeriodSlot> periods = [];
  final List<MeetingRule> meetings = [];
  bool duplicate = false;
}

class CsvImportPlan {
  CsvImportPlan(
    this.draft,
    this.rows,
    this.reusedCourses,
    this.addedCourses,
    this.addedMeetings,
  );
  final ScheduleSnapshot draft;
  final List<CsvRowResult> rows;
  final List<Course> reusedCourses;
  final int addedCourses, addedMeetings;
  bool get canCommit =>
      addedMeetings > 0 &&
      rows.where((r) => r.row.included).every((r) => r.issues.isEmpty);
}

class CsvImport {
  static const maxRows = 500;
  static const maxBytes = 2 * 1024 * 1024;
  static const template = '课程名称,星期,课时,教学周,教师,教室\r\n示例课程（请修改）,周一,第1节,全学期,,\r\n';
  static List<CsvCourseRow> read(String text) {
    if (text.length > maxBytes) {
      throw const FormatException('文件过大，请使用不超过2MB的CSV');
    }
    text = text
        .replaceFirst(RegExp(r'^\uFEFF'), '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final delimiter = detectDelimiter(text);
    final records = <_CsvRecord>[];
    var values = <String>[],
        field = StringBuffer(),
        quoted = false,
        closed = false,
        line = 1,
        start = 1;
    void endField() {
      values.add(field.toString());
      field = StringBuffer();
      closed = false;
    }

    void endRecord() {
      endField();
      if (values.any((v) => v.trim().isNotEmpty)) {
        records.add(_CsvRecord(start, values));
      }
      values = [];
      start = line + 1;
    }

    for (var i = 0; i < text.length; i++) {
      final c = text[i];
      if (quoted) {
        if (c == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            quoted = false;
            closed = true;
          }
        } else {
          field.write(c);
          if (c == '\n') line++;
        }
      } else if (c == delimiter) {
        endField();
      } else if (c == '\n') {
        endRecord();
        line++;
      } else if (c == '"') {
        if (field.toString().trim().isNotEmpty || closed) {
          throw FormatException('第$line行：引号格式错误');
        }
        field = StringBuffer();
        quoted = true;
      } else if (closed) {
        if (c.trim().isNotEmpty) throw FormatException('第$line行：引号后的内容格式错误');
      } else {
        field.write(c);
      }
      if (records.length > maxRows + 31) {
        throw const FormatException('最多导入500行，请拆分文件');
      }
    }
    if (quoted) throw FormatException('第$start行：引号没有闭合');
    if (field.isNotEmpty || values.isNotEmpty) endRecord();
    if (records.isEmpty) throw const FormatException('文件为空，请先填写模板');
    for (final record in records) {
      if (record.values.any((value) => value.runes.take(513).length > 512)) {
        throw FormatException('第${record.line}行：单个字段超过512字，请精简后重新导入');
      }
    }
    const aliases = {
      '课程名称': ['课程名称', '课程名', '课程', 'name', 'course'],
      '星期': ['星期', '周几', 'weekday', 'day'],
      '课时': ['课时', '节次', '时段', 'period', 'slot'],
      '开始节数': ['开始节数', '开始节次', '起始节数', '开始节', 'startperiod'],
      '结束节数': ['结束节数', '结束节次', '结束节', 'endperiod'],
      '教学周': ['教学周', '周次', '周数', 'weeks'],
      '教师': ['教师', '老师', 'teacher'],
      '教室': ['教室', '地点', 'room'],
    };
    final headerIndex = records
        .take(30)
        .toList()
        .indexWhere(
          (record) => record.values.any(
            (h) => aliases['课程名称']!.contains(h.trim().toLowerCase()),
          ),
        );
    if (headerIndex > 0) records.removeRange(0, headerIndex);
    if (records.length - 1 > maxRows) {
      throw const FormatException('最多导入500行，请拆分文件');
    }
    final headers = records.first.values.map((s) => s.trim()).toList();
    final columns = <String, int>{};
    for (final entry in aliases.entries) {
      final matches = [
        for (var i = 0; i < headers.length; i++)
          if (entry.value.contains(headers[i].toLowerCase())) i,
      ];
      if (matches.length > 1) throw FormatException('表头重复：${entry.key}');
      if (matches.isNotEmpty) columns[entry.key] = matches.single;
    }
    for (final key in ['课程名称', '星期', '教学周']) {
      if (!columns.containsKey(key)) throw FormatException('缺少“$key”列，请使用示例模板');
    }
    if (!columns.containsKey('课时') &&
        !(columns.containsKey('开始节数') && columns.containsKey('结束节数'))) {
      throw const FormatException('缺少“课时”列，请使用示例模板');
    }
    return [
      for (final record in records.skip(1))
        CsvCourseRow(
          line: record.line,
          name: _cell(record, columns['课程名称']),
          weekday: _cell(record, columns['星期']),
          periods: columns.containsKey('课时')
              ? _cell(record, columns['课时'])
              : _periodRange(
                  _cell(record, columns['开始节数']),
                  _cell(record, columns['结束节数']),
                ),
          weeks: _cell(record, columns['教学周']),
          teacher: _cell(record, columns['教师']),
          room: _cell(record, columns['教室']),
          sourceError: record.values.length == headers.length
              ? null
              : '列数与表头不一致，请编辑修正或排除该行',
        ),
    ];
  }

  /// Infer only the separator, without inspecting or executing cell contents.
  static String detectDelimiter(String text) {
    final samples = <Map<String, int>>[];
    var counts = <String, int>{',': 0, '\t': 0, ';': 0};
    var quoted = false, lines = 0;
    for (var i = 0; i < text.length && lines < 30; i++) {
      final c = text[i];
      if (c == '"') {
        if (quoted && i + 1 < text.length && text[i + 1] == '"') {
          i++;
        } else {
          quoted = !quoted;
        }
      } else if (!quoted) {
        if (counts.containsKey(c)) counts[c] = counts[c]! + 1;
        if (c == '\r' || c == '\n') {
          if (counts.values.any((v) => v > 0)) samples.add(counts);
          counts = {',': 0, '\t': 0, ';': 0};
          if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
          lines++;
        }
      }
    }
    if (counts.values.any((v) => v > 0)) samples.add(counts);
    final scores = <String, int>{};
    for (final delimiter in [',', '\t', ';']) {
      final frequencies = <int, int>{};
      var positive = 0;
      for (final row in samples) {
        final n = row[delimiter]!;
        if (n > 0) {
          frequencies[n] = (frequencies[n] ?? 0) + 1;
          positive++;
        }
      }
      var consistency = 0, width = 0;
      for (final entry in frequencies.entries) {
        if (entry.value > consistency ||
            (entry.value == consistency && entry.key > width)) {
          consistency = entry.value;
          width = entry.key;
        }
      }
      scores[delimiter] =
          consistency * 10000 + positive * 100 + (width > 64 ? 64 : width);
    }
    return scores.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }

  static String _periodRange(String start, String end) =>
      start == end ? start : '$start-$end';

  static String _cell(_CsvRecord row, int? index) =>
      index == null || index >= row.values.length
      ? ''
      : row.values[index].trim();
  static String _compact(String value) => value.replaceAll(RegExp(r'\s'), '');
  static int weekday(String input) {
    final s = _compact(input)
        .toLowerCase()
        .replaceAll('星期', '')
        .replaceAll('周', '')
        .replaceAll('礼拜', '');
    final number =
        int.tryParse(s) ??
        {
          '一': 1,
          '二': 2,
          '三': 3,
          '四': 4,
          '五': 5,
          '六': 6,
          '日': 7,
          '天': 7,
          'mon': 1,
          'monday': 1,
          'tue': 2,
          'tues': 2,
          'tuesday': 2,
          'wed': 3,
          'wednesday': 3,
          'thu': 4,
          'thur': 4,
          'thursday': 4,
          'fri': 5,
          'friday': 5,
          'sat': 6,
          'saturday': 6,
          'sun': 7,
          'sunday': 7,
        }[s];
    if (number == null || number < 1 || number > 7) {
      throw const FormatException('星期请填写周一至周日或1–7');
    }
    return number;
  }

  static WeekPattern weeks(String input, int total) {
    var s = _compact(input).replaceAll(RegExp('[～~—–－至]'), '-');
    if (s == '全学期') return WeekPattern.range(1, total);
    final set = <int>{};
    final patterns = <WeekPattern>[];
    for (final group in s.split(RegExp('[;；]'))) {
      final parts = group.split(RegExp('[,，、]'));
      if (parts.length > 1 &&
          RegExp('[单双]').hasMatch(parts.last) &&
          parts
              .take(parts.length - 1)
              .any((p) => !RegExp('[单双]').hasMatch(p))) {
        throw const FormatException('单双周适用范围不明确，请将各段分别标明，例如1-7单周;8-12双周');
      }
      for (final part in parts) {
        if (part.contains('单') && part.contains('双')) {
          throw const FormatException('同一周次范围不能同时标为单双周');
        }
        final kind = part.contains('单')
            ? WeekPatternKind.odd
            : part.contains('双')
            ? WeekPatternKind.even
            : WeekPatternKind.range;
        final cleaned = part.replaceAll(RegExp(r'[第周单双()（）\[\]]'), '');
        final match = RegExp(r'^(\d+)(?:-(\d+))?$').firstMatch(cleaned);
        if (match == null) throw FormatException('教学周请填写1–$total内的范围或指定周');
        final a = int.parse(match[1]!), b = int.parse(match[2] ?? match[1]!);
        if (a < 1 || b < a || b > total) {
          throw FormatException('教学周须在1–$total周内，且起始不晚于结束');
        }
        if (kind != WeekPatternKind.range && match[2] == null) {
          throw const FormatException('单双周请填写范围，例如1-16单周');
        }
        final pattern = switch (kind) {
          WeekPatternKind.odd => WeekPattern.odd(a, b),
          WeekPatternKind.even => WeekPattern.even(a, b),
          _ => WeekPattern.range(a, b),
        };
        if (pattern.weeksThrough(total).isEmpty) {
          throw const FormatException('所选教学周没有有效课次');
        }
        patterns.add(pattern);
        set.addAll(pattern.weeksThrough(total));
      }
    }
    if (set.isEmpty) throw const FormatException('请填写教学周');
    if (patterns.length == 1 && s.contains('-')) return patterns.single;
    return WeekPattern.custom(set);
  }

  static List<PeriodSlot> periods(String input, List<PeriodSlot> saved) {
    final canonical = canonicalPeriods(saved);
    final regular = canonical.where((p) => !isOptionalPeriod(p)).toList();
    final s = _compact(input)
        .replaceAll(RegExp(r'[第节课]'), '')
        .replaceAll(RegExp('[～~—–－至]'), '-');
    final range = RegExp(r'^(\d+)(?:-(\d+))?$').firstMatch(s);
    if (range != null) {
      final a = int.parse(range[1]!), b = int.parse(range[2] ?? range[1]!);
      if (a < 1 || b < a || b > regular.length) {
        throw FormatException('找不到对应课时：$input，请选择已设置的课时');
      }
      return regular.sublist(a - 1, b);
    }
    final matches = canonical
        .where((p) => _compact(p.label) == _compact(input))
        .toList();
    if (matches.length != 1) throw FormatException('课时“$input”无法唯一匹配，请在预览中选择');
    return matches;
  }

  static CsvImportPlan plan(
    ScheduleSnapshot current,
    List<CsvCourseRow> input,
    String Function(String) newId,
  ) {
    final term = current.term;
    if (term == null || current.periods.isEmpty) {
      throw StateError('请先完成校历和学校作息设置');
    }
    if (input.length > maxRows) throw const FormatException('最多导入500行');
    final courses = [...current.courses],
        rules = [...current.rules],
        results = <CsvRowResult>[];
    final reused = <String, Course>{}, origins = <String, CsvRowResult>{};
    final colors = [
      0xFFE6F0FF,
      0xFFE9F6EE,
      0xFFF0EBFF,
      0xFFFFF1E8,
      0xFFE8F5F9,
      0xFFFFEDF2,
    ];
    for (final row in input) {
      final result = CsvRowResult(row);
      results.add(result);
      if (!row.included) continue;
      try {
        if (row.sourceError != null) throw FormatException(row.sourceError!);
        if (row.name.trim().isEmpty || row.name.runes.length > 160) {
          throw const FormatException('课程名称必填，且不超过160字');
        }
        final day = weekday(row.weekday),
            pattern = weeks(row.weeks, term.totalWeeks);
        final slots = periods(row.periods, current.periods);
        result.periods.addAll(slots);
        final matches = courses
            .where((c) => c.fullName.trim() == row.name.trim())
            .toList();
        Course course;
        if (row.reuseCourseId != null) {
          final chosen = matches
              .where((c) => c.id == row.reuseCourseId)
              .toList();
          if (chosen.length != 1) {
            throw const FormatException('已选择的课程不再匹配，请重新选择');
          }
          course = chosen.single;
        } else if (matches.length > 1) {
          throw const FormatException('存在多门同名课程，请选择要复用的课程');
        } else if (matches.isNotEmpty) {
          course = matches.single;
        } else {
          course = Course(
            id: newId('course'),
            fullName: row.name.trim(),
            teacher: row.teacher.isEmpty ? null : row.teacher,
            room: row.room.isEmpty ? null : row.room,
            colorValue: colors[courses.length % colors.length],
          );
        }
        final isExisting = current.courses.any((c) => c.id == course.id);
        final staged = <MeetingRule>[];
        for (final slot in slots) {
          final teacher = row.teacher.isEmpty ? course.teacher : row.teacher;
          final room = row.room.isEmpty ? course.room : row.room;
          final duplicate = rules.any(
            (r) =>
                r.courseId == course.id &&
                r.weekday == day &&
                r.slotId == slot.id &&
                _sameWeeks(r.weeks, pattern, term.totalWeeks) &&
                (r.teacherOverride ?? course.teacher) == teacher &&
                (r.roomOverride ?? course.room) == room,
          );
          if (!duplicate) {
            staged.add(
              MeetingRule(
                id: newId('rule'),
                courseId: course.id,
                weekday: day,
                slotId: slot.id,
                weeks: pattern,
                teacherOverride: teacher == course.teacher ? null : teacher,
                roomOverride: room == course.room ? null : room,
              ),
            );
          }
        }
        result.duplicate = staged.isEmpty;
        if (rules.length - current.rules.length + staged.length > 500) {
          throw const FormatException('展开后的新增安排最多500条，请拆分文件或缩小课时范围');
        }
        if (staged.isNotEmpty) {
          if (!courses.any((c) => c.id == course.id)) courses.add(course);
          if (isExisting) reused[course.id] = course;
          rules.addAll(staged);
          result.meetings.addAll(staged);
          for (final r in staged) {
            origins[r.id] = result;
          }
        }
      } catch (error) {
        result.issues.add(
          error.toString().replaceFirst(
            RegExp(r'^(FormatException|Invalid argument):\s*'),
            '',
          ),
        );
      }
    }
    final draft = ScheduleSnapshot(
      term: current.term,
      periods: current.periods,
      courses: courses,
      rules: rules,
      changes: current.changes,
      additions: current.additions,
      revision: current.revision,
    );
    final pending = origins.values.toSet();
    for (final conflict in OccurrenceResolver(draft).conflictSamples()) {
      for (final occurrence in [conflict.first, conflict.second]) {
        final result = origins[occurrence.ruleId];
        if (result != null) {
          final message =
              '课程冲突：${conflict.first.title}与${conflict.second.title}在${conflict.actualDate.iso}重叠';
          if (result.issues.length < 3 && !result.issues.contains(message)) {
            result.issues.add(message);
          }
          pending.remove(result);
        }
      }
      if (pending.isEmpty) break;
    }
    return CsvImportPlan(
      draft,
      results,
      reused.values.toList(),
      courses.length - current.courses.length,
      rules.length - current.rules.length,
    );
  }

  static bool _sameWeeks(WeekPattern a, WeekPattern b, int total) =>
      a.weeksThrough(total).join(',') == b.weeksThrough(total).join(',');
}

class _CsvRecord {
  const _CsvRecord(this.line, this.values);
  final int line;
  final List<String> values;
}
