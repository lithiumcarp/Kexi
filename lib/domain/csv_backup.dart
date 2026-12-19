import 'dart:convert';

import 'calendar.dart';
import 'models.dart';

/// A versioned, complete course archive. CRC detects truncation/accidental edits;
/// it is not encryption or authentication. Profile/preferences are not included.
class CsvBackup {
  static const maxBytes = 2 * 1024 * 1024, maxRecords = 10000;
  static const headers = [
    '课序备份版本',
    '记录类型',
    'ID',
    '名称',
    '简称',
    '教师',
    '教室',
    '颜色',
    '首周日期',
    '总周数',
    '节次名称',
    '开始分钟',
    '结束分钟',
    '排序',
    '分组',
    '课程ID',
    '星期',
    '课时ID',
    '周次类型',
    '开始周',
    '结束周',
    '指定周',
    '原规则ID',
    '原日期',
    '变动类型',
    '实际日期',
    '变动修订',
    '课表修订',
    '空值字段',
    '转义字段',
    '记录数',
    '校验值',
  ];

  /// Version 2 (schema v6) appends the subject icon column. Version 1 is still
  /// written whenever a schedule uses no v6-only data, so older 2.8.x builds
  /// can restore it; both versions are always readable.
  static const headersV2 = [...headers, '图标'];

  static bool needsV2(ScheduleSnapshot snapshot) =>
      snapshot.courses.any((c) => c.iconKey != null) ||
      snapshot.rules.any((r) => r.hasExplicitTime || r.slotId == null);

  static String encode(ScheduleSnapshot snapshot) {
    snapshot.validate();
    if (snapshot.term == null) throw const FormatException('请先建立校历，再导出课表备份');
    if (snapshot.term!.totalWeeks > 60) {
      throw const FormatException('备份支持1–60教学周');
    }
    final v2 = needsV2(snapshot);
    final columns = v2 ? headersV2 : headers;
    final version = v2 ? '2' : '1';
    final rows = <List<String>>[columns];
    void add(String type, Map<String, Object?> fields) {
      final values = <String, String>{'课序备份版本': version, '记录类型': type};
      final nulls = <String>[], escaped = <String>[];
      for (final entry in fields.entries) {
        if (entry.value == null) {
          nulls.add(entry.key);
          values[entry.key] = '';
        } else {
          var value = entry.value.toString();
          if (value.contains('\u0000')) {
            throw const FormatException('课表文字包含无法备份的空字符，请编辑对应内容后重试');
          }
          if (entry.value is String && _formula(value)) {
            value = "'$value";
            escaped.add(entry.key);
          }
          values[entry.key] = value;
        }
      }
      values['空值字段'] = nulls.join('|');
      values['转义字段'] = escaped.join('|');
      rows.add([for (final h in columns) values[h] ?? '']);
    }

    add('基本信息', {'课表修订': snapshot.revision});
    final term = snapshot.term!;
    add('校历', {
      'ID': term.id,
      '首周日期': term.firstMonday.iso,
      '总周数': term.totalWeeks,
    });
    for (final p in snapshot.periods) {
      add('作息', {
        'ID': p.id,
        '节次名称': p.label,
        '开始分钟': p.startMinute,
        '结束分钟': p.endMinute,
        '排序': p.order,
        '分组': p.session?.name,
      });
    }
    for (final c in snapshot.courses) {
      add('课程', {
        'ID': c.id,
        '名称': c.fullName,
        '简称': c.shortName,
        '教师': c.teacher,
        '教室': c.room,
        '颜色': c.colorValue,
        if (v2) '图标': c.iconKey,
      });
    }
    for (final r in snapshot.rules) {
      add('安排', {
        'ID': r.id,
        '课程ID': r.courseId,
        '星期': r.weekday,
        '课时ID': r.slotId,
        '周次类型': r.weeks.kind.name,
        '开始周': r.weeks.startWeek,
        '结束周': r.weeks.endWeek,
        '指定周': r.weeks.customWeeks.join('|'),
        '教师': r.teacherOverride,
        '教室': r.roomOverride,
        if (v2) '开始分钟': r.startMinute,
        if (v2) '结束分钟': r.endMinute,
      });
    }
    for (final c in snapshot.effectiveChanges.values) {
      add('变动', {
        'ID': c.originId,
        '原规则ID': c.ruleId,
        '原日期': c.originalDate.iso,
        '变动类型': c.kind.name,
        '变动修订': c.revision,
        '实际日期': c.actualDate?.iso,
        '开始分钟': c.startMinute,
        '结束分钟': c.endMinute,
        '教师': c.teacherOverride,
        '教室': c.roomOverride,
      });
    }
    for (final a in snapshot.additions) {
      add('补课', {
        'ID': a.id,
        '课程ID': a.courseId,
        '实际日期': a.actualDate.iso,
        '开始分钟': a.startMinute,
        '结束分钟': a.endMinute,
        '教师': a.teacherOverride,
        '教室': a.roomOverride,
      });
    }
    if (rows.length > maxRecords + 1) {
      throw const FormatException('课表超过10000条备份记录');
    }
    if (rows.any((r) => r.any((v) => v.length > 16384))) {
      throw const FormatException('备份中有超过16384字的字段，暂无法导出');
    }
    final checksum = _crc(_write(rows));
    add('校验', {'记录数': rows.length - 1, '校验值': checksum});
    final csv = _write(rows);
    if (utf8.encode(csv).length + 3 > maxBytes) {
      throw const FormatException('课表备份超过2MB，暂无法导出');
    }
    return csv;
  }

  static ScheduleSnapshot decode(String text) {
    if (utf8.encode(text).length > maxBytes) {
      throw const FormatException('备份文件超过2MB');
    }
    final rows = _read(text.replaceFirst(RegExp(r'^\uFEFF'), ''));
    final v2 = rows.isNotEmpty && _same(rows.first, headersV2);
    if (rows.length < 4 || !(v2 || _same(rows.first, headers))) {
      throw const FormatException('请选择课汐完整备份CSV；普通课程CSV请到课程管理导入');
    }
    final columns = v2 ? headersV2 : headers;
    final version = v2 ? '2' : '1';
    if (rows.length > maxRecords + 2 ||
        rows.any((r) => r.length != columns.length)) {
      throw const FormatException('备份记录或列数不符合格式');
    }
    if (rows.skip(1).any((r) => r[0] != version)) {
      throw const FormatException('暂不支持此备份版本');
    }
    _Row row0(List<String> values) => _Row(values, columns);
    final footer = row0(rows.last);
    final body = rows.sublist(0, rows.length - 1);
    if (footer.s('记录类型') != '校验' ||
        footer.i('记录数') != body.length - 1 ||
        footer.s('校验值') != _crc(_write(body))) {
      throw const FormatException('备份校验失败：文件缺失记录或已被改动，请选择原始文件');
    }
    TeachingTerm? term;
    int? revision;
    final periods = <PeriodSlot>[],
        courses = <Course>[],
        rules = <MeetingRule>[],
        changes = <OccurrenceChange>[],
        additions = <AddedOccurrence>[];
    final changeIds = <String>{};
    for (var n = 1; n < rows.length - 1; n++) {
      try {
        final row = row0(rows[n]);
        switch (row.s('记录类型')) {
          case '基本信息':
            if (revision != null) throw const FormatException('基本信息重复');
            revision = row.i('课表修订');
            if (revision < 0) throw const FormatException('课表修订无效');
          case '校历':
            if (term != null) throw const FormatException('校历重复');
            final weeks = row.i('总周数');
            if (weeks < 1 || weeks > 60) {
              throw const FormatException('教学周必须为1–60');
            }
            term = TeachingTerm(
              id: row.s('ID'),
              firstMonday: row.date('首周日期'),
              totalWeeks: weeks,
            );
          case '作息':
            final session = row.optional('分组');
            periods.add(
              PeriodSlot(
                id: row.s('ID'),
                label: row.s('节次名称'),
                startMinute: row.i('开始分钟'),
                endMinute: row.i('结束分钟'),
                order: row.i('排序'),
                session: session == null
                    ? null
                    : SchoolSession.values.byName(session),
              ),
            );
          case '课程':
            final color = row.optionalInt('颜色');
            if (color != null && (color < -0x80000000 || color > 0xFFFFFFFF)) {
              throw const FormatException('课程颜色无效');
            }
            courses.add(
              Course(
                id: row.s('ID'),
                fullName: row.s('名称'),
                shortName: row.optional('简称'),
                teacher: row.optional('教师'),
                room: row.optional('教室'),
                colorValue: color,
                iconKey: v2 ? row.optional('图标') : null,
              ),
            );
          case '安排':
            final start = row.i('开始周'), end = row.i('结束周');
            final kind = WeekPatternKind.values.byName(row.s('周次类型'));
            final custom = row.s('指定周').isEmpty
                ? <int>{}
                : row.s('指定周').split('|').map(int.parse).toSet();
            final pattern = switch (kind) {
              WeekPatternKind.range => WeekPattern.range(start, end),
              WeekPatternKind.odd => WeekPattern.odd(start, end),
              WeekPatternKind.even => WeekPattern.even(start, end),
              WeekPatternKind.custom => WeekPattern.custom(custom),
            };
            if ((kind != WeekPatternKind.custom && custom.isNotEmpty) ||
                pattern.startWeek != start ||
                pattern.endWeek != end) {
              throw const FormatException('周次数据不一致');
            }
            rules.add(
              MeetingRule(
                id: row.s('ID'),
                courseId: row.s('课程ID'),
                weekday: row.i('星期'),
                slotId: v2 ? row.optional('课时ID') : row.s('课时ID'),
                weeks: pattern,
                teacherOverride: row.optional('教师'),
                roomOverride: row.optional('教室'),
                startMinute: v2 ? row.optionalInt('开始分钟') : null,
                endMinute: v2 ? row.optionalInt('结束分钟') : null,
              ),
            );
          case '变动':
            final kind = ChangeKind.values.byName(row.s('变动类型'));
            final change = kind == ChangeKind.cancel
                ? OccurrenceChange.cancel(
                    ruleId: row.s('原规则ID'),
                    originalDate: row.date('原日期'),
                    revision: row.i('变动修订'),
                  )
                : OccurrenceChange.replace(
                    ruleId: row.s('原规则ID'),
                    originalDate: row.date('原日期'),
                    revision: row.i('变动修订'),
                    actualDate: row.optionalDate('实际日期'),
                    startMinute: row.optionalInt('开始分钟'),
                    endMinute: row.optionalInt('结束分钟'),
                    teacherOverride: row.optional('教师'),
                    roomOverride: row.optional('教室'),
                  );
            if (row.s('ID') != change.originId ||
                !changeIds.add(change.originId)) {
              throw const FormatException('单次变动身份重复或不一致');
            }
            if (kind == ChangeKind.cancel &&
                [
                  '实际日期',
                  '开始分钟',
                  '结束分钟',
                  '教师',
                  '教室',
                ].any((h) => row.optional(h) != null)) {
              throw const FormatException('停课记录含有不一致数据');
            }
            changes.add(change);
          case '补课':
            additions.add(
              AddedOccurrence(
                id: row.s('ID'),
                courseId: row.s('课程ID'),
                actualDate: row.date('实际日期'),
                startMinute: row.i('开始分钟'),
                endMinute: row.i('结束分钟'),
                teacherOverride: row.optional('教师'),
                roomOverride: row.optional('教室'),
              ),
            );
          default:
            throw const FormatException('未知备份记录类型');
        }
      } catch (error) {
        throw FormatException('备份第${n + 1}条记录无效：${_message(error)}');
      }
    }
    if (term == null || revision == null) {
      throw const FormatException('备份缺少校历或基本信息');
    }
    final result = ScheduleSnapshot(
      term: term,
      periods: periods,
      courses: courses,
      rules: rules,
      changes: changes,
      additions: additions,
      revision: revision,
    );
    try {
      result.validate();
    } catch (error) {
      throw FormatException('备份课表关联或时间无效：${_message(error)}');
    }
    return result;
  }

  static ScheduleSnapshot forRestore(
    ScheduleSnapshot archive,
    ScheduleSnapshot current,
  ) {
    archive.validate();
    return ScheduleSnapshot(
      term: archive.term,
      periods: archive.periods,
      courses: archive.courses,
      rules: archive.rules,
      changes: archive.changes,
      additions: archive.additions,
      revision: current.revision,
    );
  }

  static String _message(Object error) => error.toString().replaceFirst(
    RegExp(r'^(FormatException|Bad state|Invalid argument\(s\)):\s*'),
    '',
  );
  static bool _formula(String s) =>
      RegExp(r'^[\s\uFEFF]*[=+\-@＝＋－＠]').hasMatch(s) ||
      s.startsWith('\t') ||
      s.startsWith('\r') ||
      s.startsWith('\n');
  static bool _same(List<String> a, List<String> b) =>
      a.length == b.length &&
      List.generate(a.length, (i) => a[i] == b[i]).every((v) => v);
  static String _write(List<List<String>> rows) =>
      '${rows.map((r) => r.map((v) => '"${v.replaceAll('"', '""')}"').join(',')).join('\r\n')}\r\n';
  static final _crcTable = List.generate(256, (i) {
    var c = i;
    for (var n = 0; n < 8; n++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
    }
    return c;
  });
  static String _crc(String text) {
    var crc = 0xFFFFFFFF;
    for (final byte in utf8.encode(text)) {
      crc = _crcTable[(crc ^ byte) & 255] ^ (crc >>> 8);
    }
    return ((crc ^ 0xFFFFFFFF) & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0');
  }

  static List<List<String>> _read(String text) {
    final result = <List<String>>[];
    var row = <String>[],
        field = StringBuffer(),
        quoted = false,
        closed = false;
    void endField() {
      final value = field.toString();
      if (value.length > 16384) throw const FormatException('备份字段过长');
      row.add(value);
      field = StringBuffer();
      closed = false;
    }

    void endRow() {
      endField();
      if (row.any((v) => v.isNotEmpty)) result.add(row);
      row = [];
      if (result.length > maxRecords + 2) throw const FormatException('备份记录过多');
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
        }
      } else if (c == ',') {
        endField();
      } else if (c == '\r' || c == '\n') {
        endRow();
        if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      } else if (c == '"') {
        if (field.isNotEmpty || closed) throw const FormatException('备份引号格式无效');
        quoted = true;
      } else {
        if (closed) throw const FormatException('备份引号后有多余内容');
        field.write(c);
      }
      if (row.length > headersV2.length) {
        throw const FormatException('备份列数过多');
      }
    }
    if (quoted) throw const FormatException('备份引号未闭合');
    if (field.isNotEmpty || row.isNotEmpty || closed) endRow();
    return result;
  }
}

class _Row {
  _Row(List<String> values, [List<String> columns = CsvBackup.headers])
    : _values = {
        for (var i = 0; i < columns.length; i++) columns[i]: values[i],
      } {
    final nulls = s('空值字段').isEmpty ? <String>{} : s('空值字段').split('|').toSet();
    final escapes = s('转义字段').isEmpty
        ? <String>{}
        : s('转义字段').split('|').toSet();
    final reserved = {'课序备份版本', '记录类型', '空值字段', '转义字段', '记录数', '校验值'};
    for (final h in {...nulls, ...escapes}) {
      if (!_values.containsKey(h) || reserved.contains(h)) {
        throw const FormatException('备份字段标记无效');
      }
    }
    for (final h in nulls) {
      if (s(h).isNotEmpty || escapes.contains(h)) {
        throw const FormatException('备份空值标记不一致');
      }
      _values[h] = null;
    }
    for (final h in escapes) {
      final value = s(h);
      if (!value.startsWith("'") || !CsvBackup._formula(value.substring(1))) {
        throw const FormatException('备份转义标记无效');
      }
      _values[h] = value.substring(1);
    }
  }
  final Map<String, String?> _values;
  String s(String h) => _values[h] ?? '';
  String? optional(String h) => _values[h];
  int i(String h) => int.parse(s(h));
  int? optionalInt(String h) => optional(h) == null ? null : i(h);
  CalendarDate date(String h) => CalendarDate.parse(s(h));
  CalendarDate? optionalDate(String h) => optional(h) == null ? null : date(h);
}
