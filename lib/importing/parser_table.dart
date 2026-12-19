part of 'import_document.dart';

class _TableRecord {
  const _TableRecord(this.line, this.values, this.raw);
  final int line;
  final List<String> values;
  final String raw;
}

List<_TableRecord> _readTable(String text) {
  final delimiter = _tableDelimiter(text), records = <_TableRecord>[];
  var values = <String>[],
      field = StringBuffer(),
      quoted = false,
      closed = false,
      line = 1,
      startLine = 1,
      startOffset = 0;
  void endField() {
    if (field.length > 16384 || values.length >= 128) {
      throw FormatException('第$line行：字段或列数超过限制');
    }
    values.add(field.toString());
    field = StringBuffer();
    closed = false;
  }

  void endRow(int end) {
    endField();
    if (values.any((s) => s.trim().isNotEmpty)) {
      records.add(
        _TableRecord(startLine, values, text.substring(startOffset, end)),
      );
    }
    values = [];
    if (records.length > 1000) throw const FormatException('表格超过1000行，请拆分文件');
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
      } else if (c == '\r' || c == '\n') {
        field.write('\n');
        if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
        line++;
      } else {
        field.write(c);
      }
    } else if (c == delimiter) {
      endField();
    } else if (c == '\r' || c == '\n') {
      endRow(i);
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      line++;
      startLine = line;
      startOffset = i + 1;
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
  }
  if (quoted) throw FormatException('第$startLine行：引号没有闭合');
  if (field.isNotEmpty || values.isNotEmpty || closed) endRow(text.length);
  return records;
}

String _halfWidth(String value) => String.fromCharCodes(
  value.codeUnits.map((c) => c >= 0xff01 && c <= 0xff5e ? c - 0xfee0 : c),
);

String _header(String s) =>
    _halfWidth(s)
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\((?:必填|选填|可选|required|optional)\)'), '')
        .replaceAll(RegExp(r'[\s_\-()"]'), '');

// A course's week list can contain separators on every row. Prefer a
// recognisable header over counting the punctuation in those cells.
String _tableDelimiter(String text) {
  final fallback = CsvImport.detectDelimiter(text);
  final candidates = <(String, int)>[];
  final lines = const LineSplitter()
      .convert(text.substring(0, text.length.clamp(0, 32768)))
      .take(30);
  for (final separator in [',', '\t', ';']) {
    var best = 0;
    for (final line in lines) {
      if (!line.contains(separator)) continue;
      final cells = line.split(separator);
      final map = _inferMapping(cells, []);
      final dayCount = cells.where((cell) => _dayColumn(cell) != null).length;
      final recognized = map.containsKey('name') && map.length >= 2
          ? map.length + 8
          : dayCount >= 3
          ? dayCount
          : 0;
      if (recognized > best) best = recognized;
    }
    candidates.add((separator, best));
  }
  candidates.sort((a, b) => b.$2.compareTo(a.$2));
  return candidates.first.$2 > candidates[1].$2
      ? candidates.first.$1
      : fallback;
}

const _columnAliases = <String, List<String>>{
  'name': [
    '课程名称',
    '课程名',
    '课程',
    '科目',
    'name',
    'course',
    'coursename',
    'subject',
    'summary',
    '课程全称',
    '教学科目',
  ],
  'weekday': ['星期', '周几', '星期几', '上课星期', '上课日', 'weekday', 'day', 'dayofweek'],
  'periods': ['节次', '课时', '时段', '上课节次', 'period', 'periods', 'slot'],
  'startPeriod': ['开始节数', '开始节次', '起始节数', '开始节', 'startperiod', 'startslot'],
  'endPeriod': ['结束节数', '结束节次', '结束节', 'endperiod', 'endslot'],
  'weeks': ['教学周', '周数', '周次', '上课周次', 'weeks', 'week', 'weeknumbers'],
  'startWeek': ['开始周', '起始周', '开始周次', 'startweek'],
  'endWeek': ['结束周', '结束周次', 'endweek'],
  'parity': ['单双周', '单双', '周类型', 'parity', 'weektype'],
  'teacher': [
    '教师',
    '老师',
    '任课教师',
    '授课教师',
    '教师姓名',
    '任课老师',
    'teacher',
    'instructor',
  ],
  'room': ['教室', '地点', '上课地点', '上课教室', '教学地点', 'room', 'location', 'classroom'],
  'startTime': ['开始时间', '上课时间', '开始钟点', 'starttime', 'start', 'dtstart'],
  'endTime': ['结束时间', '下课时间', '结束钟点', 'endtime', 'end', 'dtend'],
  'timeRange': ['起止时间', '上课起止时间', '钟点范围', '时间段', 'timerange'],
  'date': ['日期', '上课日期', '实际日期', 'date'],
};
const _idHeaders = ['uid', 'sourceid', 'eventid', '安排id', '源id'];

Map<String, int> _inferMapping(List<String> headers, List<String> notes) {
  final mapping = <String, int>{};
  for (final entry in _columnAliases.entries) {
    final indexes = [
      for (var i = 0; i < headers.length; i++)
        if (entry.value.contains(_header(headers[i]))) i,
    ];
    if (indexes.length == 1) mapping[entry.key] = indexes.single;
    if (indexes.length > 1) {
      notes.add('“${headers[indexes.first]}”含多个候选列，请确认列对应关系');
    }
  }
  return mapping;
}

int? _tryWeekday(String value) {
  try {
    return CsvImport.weekday(_halfWidth(value));
  } catch (_) {
    return null;
  }
}

int? _dayColumn(String value) {
  final label = _halfWidth(value).trim().replaceAll('"', '');
  if (!RegExp(
    r'^(?:周|星期|礼拜|mon|tue|wed|thu|fri|sat|sun)',
    caseSensitive: false,
  ).hasMatch(label)) {
    return null;
  }
  return _tryWeekday(label);
}

CalendarDate _parseDate(String value) {
  final match = RegExp(r'^(\d{4})[-/年](\d{1,2})[-/月](\d{1,2})日?$')
      .firstMatch(_halfWidth(value).trim());
  if (match == null) throw const FormatException('日期请填写YYYY-MM-DD');
  return CalendarDate(
    int.parse(match[1]!),
    int.parse(match[2]!),
    int.parse(match[3]!),
  );
}

int _clock(String value) {
  final match = RegExp(r'^(\d{1,2})[:：](\d{2})(?::(\d{2}))?$')
      .firstMatch(_halfWidth(value).trim());
  if (match == null || (match[3] != null && match[3] != '00')) {
    throw const FormatException('时间须精确到整分钟，包含秒或无法识别的钟点需要核对');
  }
  return parseClock('${match[1]!.padLeft(2, '0')}:${match[2]}');
}

class _TableMetadata {
  CalendarDate? firstMonday;
  int? totalWeeks;
  bool ambiguousFirstMonday = false, ambiguousTotalWeeks = false;
  final periods = <PeriodSlot>[];
  final consumed = <int>{};
  final notes = <String>[];
}

_TableMetadata _metadata(List<_TableRecord> records) {
  final meta = _TableMetadata();
  for (var i = 0; i < records.length; i++) {
    final row = records[i].values;
    final combined = row
        .map((cell) => cell.trim())
        .where((cell) => cell.isNotEmpty)
        .join(':');
    final first = RegExp(
      r'^(?:首周日期|第一教学周周一|firstmonday)\s*[:：,]\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(combined);
    final total = RegExp(
      r'^(?:总教学周数|总周数|totalweeks)\s*[:：,]\s*(\d+)\s*$',
      caseSensitive: false,
    ).firstMatch(combined);
    if (first != null) {
      try {
        final d = _parseDate(first[1]!.trim());
        if (d.weekday != 1) throw const FormatException('首周日期必须是周一');
        if (meta.firstMonday != null && meta.firstMonday != d) {
          throw const FormatException('文件包含不一致的首周日期');
        }
        meta.firstMonday = d;
      } catch (e) {
        meta.notes.add(_errorMessage(e));
        meta.firstMonday = null;
        meta.ambiguousFirstMonday = true;
      }
      meta.consumed.add(i);
    }
    if (total != null) {
      final n = int.parse(total[1]!);
      if (n < 1 ||
          n > 60 ||
          (meta.totalWeeks != null && meta.totalWeeks != n)) {
        meta.notes.add('总教学周数无效或不一致，请确认1–60周');
        meta.totalWeeks = null;
        meta.ambiguousTotalWeeks = true;
      } else {
        meta.totalWeeks = n;
      }
      meta.consumed.add(i);
    }
    final map = _inferMapping(row, []);
    if (map.length == 3 &&
        map.containsKey('periods') &&
        map.containsKey('startTime') &&
        map.containsKey('endTime') &&
        Iterable<int>.generate(row.length).every(
          (index) => row[index].trim().isEmpty || map.containsValue(index),
        )) {
      meta.consumed.add(i);
      for (var j = i + 1; j < records.length; j++) {
        final values = records[j].values;
        String at(String key) =>
            map[key]! < values.length ? values[map[key]!] : '';
        if (!RegExp(r'^(?:第\s*)?\d+(?:\s*节)?$')
            .hasMatch(at('periods').trim())) {
          break;
        }
        try {
          final label = at('periods').trim(),
              start = _clock(at('startTime')),
              end = _clock(at('endTime'));
          final number = int.parse(RegExp(r'\d+').firstMatch(label)![0]!);
          final p = PeriodSlot(
            id: 'import-period-$number',
            label: label,
            startMinute: start,
            endMinute: end,
            order: number - 1,
          );
          if (number < 1 ||
              meta.periods.any((p) => p.id == 'import-period-$number')) {
            throw const FormatException('作息节次重复或无效');
          }
          meta.periods.add(p);
          meta.consumed.add(j);
        } catch (e) {
          throw FormatException('第${records[j].line}行作息：${_errorMessage(e)}');
        }
      }
    }
  }
  meta.periods.sort((a, b) => a.order.compareTo(b.order));
  if (meta.ambiguousFirstMonday) meta.firstMonday = null;
  if (meta.ambiguousTotalWeeks) meta.totalWeeks = null;
  if (findPeriodOverlaps(meta.periods).isNotEmpty) {
    meta.notes.add('文件中的学校作息存在重叠，请核对');
  }
  return meta;
}

SmartImportDocument _parseTable(
  SmartImportRequest request,
  List<_TableRecord> records,
  String format,
  List<String> sheetNames,
  List<String> merges,
) {
  if (records.isEmpty) throw const FormatException('所选表格为空');
  final meta = _metadata(records), notes = <String>[];
  notes.addAll(meta.notes);
  final remaining = [
    for (var i = 0; i < records.length; i++)
      if (!meta.consumed.contains(i)) records[i],
  ];
  if (remaining.isEmpty) {
    return SmartImportDocument(
      name: request.name,
      format: format,
      periods: meta.periods,
      firstMonday: meta.firstMonday,
      totalWeeks: meta.totalWeeks,
      notes: notes,
      sheetNames: sheetNames,
    );
  }
  var headerIndex = 0, best = -1;
  for (var i = 0; i < remaining.length && i < 30; i++) {
    final values = remaining[i].values, mapping = _inferMapping(values, []);
    final days = values.where((v) => _dayColumn(v) != null).length;
    final score =
        mapping.length +
        (mapping.containsKey('name') ? 10 : 0) +
        (days >= 2 ? 10 + days : 0);
    if (score > best) {
      best = score;
      headerIndex = i;
    }
  }
  final headerRecord = remaining[headerIndex];
  // A low score cannot establish that the first source record is a header.
  // Preserve all records, including date-only lists and unknown labels.
  final hasHeader = best >= 2;
  final headers = hasHeader
      ? headerRecord.values
      : List.generate(
          remaining.map((r) => r.values.length).reduce((a, b) => a > b ? a : b),
          (i) => '第${i + 1}列',
        );
  if (!hasHeader) notes.add('没有识别到表头，已保留全部源行，请确认列对应关系');
  final mapping = _inferMapping(headers, notes);
  for (final entry in request.mapping.entries) {
    if (!_columnAliases.containsKey(entry.key)) continue;
    if (entry.value < 0) {
      mapping.remove(entry.key);
      continue;
    }
    if (entry.value >= headers.length) {
      notes.add('记忆的列对应关系已失效，请重新选择${entry.key}列');
      mapping.remove(entry.key);
      continue;
    }
    mapping[entry.key] = entry.value;
  }
  if (hasHeader && headerIndex > 0) {
    notes.add('已跳过表头前$headerIndex行说明；原文件仍保留在草稿中');
  }
  final data = <_TableRecord>[];
  var repeatedHeaders = 0;
  for (final record in remaining.skip(hasHeader ? headerIndex + 1 : 0)) {
    if (hasHeader &&
        format == 'csv' &&
        record.values.length == headers.length &&
        Iterable<int>.generate(headers.length)
            .every((i) => _header(record.values[i]) == _header(headers[i]))) {
      repeatedHeaders++;
    } else {
      data.add(record);
    }
  }
  if (repeatedHeaders > 0) notes.add('已识别并跳过 $repeatedHeaders 行重复表头');
  if (data.length > CsvImport.maxRows) {
    throw const FormatException('源安排超过500行，请拆分文件');
  }
  final dayColumns = <int, int>{};
  for (var i = 0; i < headers.length; i++) {
    final d = _dayColumn(headers[i]);
    if (d != null) dayColumns[i] = d;
  }
  final isGrid = dayColumns.length >= 2 && !mapping.containsKey('name');
  final result = isGrid
      ? _gridRows(headers, data, dayColumns, merges, records, notes)
      : [
          for (final record in data)
            _listRow(record, headers, mapping, meta.totalWeeks),
        ];
  final ids = <String, int>{};
  for (var i = 0; i < result.length; i++) {
    final row = result[i];
    if (!row.sourceKey.startsWith('uid:')) continue;
    final previous = ids[row.sourceKey];
    if (previous != null) {
      const message = '源标识重复，请核对多条安排，不能自动匹配更新';
      result[previous] = result[previous].copyWith(
        issues: [...result[previous].issues, message],
      );
      result[i] = row.copyWith(issues: [...row.issues, message]);
    } else {
      ids[row.sourceKey] = i;
    }
  }
  if (result.length > CsvImport.maxRows) {
    throw const FormatException('展开后的源安排超过500条，请拆分文件');
  }
  if (!isGrid && !mapping.containsKey('name')) notes.add('未能确定课程名称列，请设置列对应关系');
  return SmartImportDocument(
    name: request.name,
    format: isGrid ? '$format-grid' : format,
    headers: headers,
    table: data.map((r) => r.values).toList(),
    rows: result,
    mapping: mapping,
    firstMonday: meta.firstMonday,
    totalWeeks: meta.totalWeeks,
    periods: meta.periods,
    notes: notes,
    sheetNames: sheetNames,
  );
}

SmartImportRow _listRow(
  _TableRecord record,
  List<String> headers,
  Map<String, int> mapping,
  int? totalWeeks,
) {
  final issues = <String>[];
  final escapedColumn = headers.indexOf('课汐转义字段');
  final escaped = escapedColumn >= 0 && escapedColumn < record.values.length
      ? record.values[escapedColumn].split('|').toSet()
      : const <String>{};
  String at(String key) {
    final i = mapping[key];
    if (i == null || i >= record.values.length) return '';
    final value = record.values[i].trim();
    if (escaped.contains('$i') && value.startsWith("'")) {
      return value.substring(1);
    }
    return value;
  }

  var name = at('name'),
      day = at('weekday'),
      periods = at('periods'),
      weeks = at('weeks'),
      teacher = at('teacher'),
      room = at('room');
  if (name.isEmpty) issues.add('课程名称缺失，请选择课程名称列或补充');
  if (periods.isEmpty &&
      (at('startPeriod').isNotEmpty || at('endPeriod').isNotEmpty)) {
    final a = at('startPeriod'), b = at('endPeriod');
    periods = a == b ? a : '$a-$b';
  }
  if (weeks.isEmpty &&
      (at('startWeek').isNotEmpty || at('endWeek').isNotEmpty)) {
    final a = at('startWeek'), b = at('endWeek');
    weeks = a == b ? a : '$a-$b';
  }
  final parity = at('parity');
  if (parity.isNotEmpty && parity != '全周' && parity != '每周') {
    if (parity == '单' || parity == '单周' || parity.toLowerCase() == 'odd') {
      weeks += '单周';
    } else if (parity == '双' ||
        parity == '双周' ||
        parity.toLowerCase() == 'even') {
      weeks += '双周';
    } else {
      issues.add('单双周“$parity”无法确定，请核对');
    }
  }
  // Explicit labelled fragments only; unlabelled title text is preserved.
  final fragments = _compound(name);
  if (fragments['name'] != null) name = fragments['name']!;
  teacher = teacher.isEmpty ? fragments['teacher'] ?? '' : teacher;
  room = room.isEmpty ? fragments['room'] ?? '' : room;
  periods = periods.isEmpty ? fragments['periods'] ?? '' : periods;
  weeks = weeks.isEmpty ? fragments['weeks'] ?? '' : weeks;
  CalendarDate? date;
  int? start, end;
  if (at('date').isNotEmpty) {
    try {
      date = _parseDate(at('date'));
    } catch (e) {
      issues.add(_errorMessage(e));
    }
  }
  if (day.isNotEmpty) {
    try {
      day = CsvImport.weekday(_halfWidth(day)).toString();
    } catch (e) {
      issues.add(_errorMessage(e));
    }
  } else if (date != null) {
    day = date.weekday.toString();
  } else {
    issues.add('缺少星期或明确日期');
  }
  if (date != null && int.tryParse(day) != date.weekday) {
    issues.add('星期与明确日期不一致，请核对原值');
  }
  final startText = at('startTime'), endText = at('endTime');
  final rangeText = at('timeRange');
  if (startText.isNotEmpty || endText.isNotEmpty || rangeText.isNotEmpty) {
    try {
      TimeRange readRange(String text) {
        final parts = _halfWidth(text).split(RegExp(r'[-–—~～至到]'));
        if (parts.length != 2) throw const FormatException('请核对上课起止时间');
        return TimeRange(_clock(parts.first), _clock(parts.last));
      }

      final range = rangeText.isNotEmpty ? readRange(rangeText) : null;
      final split = startText.isEmpty && endText.isEmpty
          ? null
          : endText.isEmpty && RegExp(r'[-–—~～至到－]').hasMatch(startText)
          ? readRange(startText)
          : TimeRange(_clock(startText), _clock(endText));
      if (range != null &&
          split != null &&
          (range.startMinute != split.startMinute ||
              range.endMinute != split.endMinute)) {
        throw const FormatException('起止时间列不一致，请核对原值');
      }
      final time = range ?? split!;
      start = time.startMinute;
      end = time.endMinute;
    } catch (e) {
      issues.add(_errorMessage(e));
    }
  }
  periods = _halfWidth(periods);
  weeks = _halfWidth(weeks);
  if (periods.isEmpty && (start == null || end == null)) {
    issues.add('缺少节次或完整起止时间');
  }
  if (periods.isNotEmpty && !_validPeriodExpression(periods)) {
    issues.add('节次无法明确识别，请核对原值');
  }
  if (date == null) {
    if (weeks.isEmpty) {
      issues.add('缺少教学周；不会默认为全学期');
    } else {
      try {
        CsvImport.weeks(weeks, totalWeeks ?? 60);
      } catch (e) {
        issues.add(_errorMessage(e));
      }
    }
  }
  if (record.values
      .skip(headers.length)
      .any((cell) => cell.trim().isNotEmpty)) {
    issues.add('存在表头以外的数据，请核对列对应关系');
  }
  if (record.values.any(
    (v) =>
        v.contains('【公式没有静态值') ||
        v.contains('【单元格错误') ||
        RegExp(r'^#(?:REF!|VALUE!|N/A|DIV/0!|NAME\?|NUM!|NULL!)$')
            .hasMatch(v.trim()),
  )) {
    issues.add('存在没有静态值的公式或单元格错误，请另存为数值后核对');
  }
  final ids = [
    for (var i = 0; i < headers.length; i++)
      if (_idHeaders.contains(_header(headers[i])) &&
          i < record.values.length &&
          record.values[i].trim().isNotEmpty)
        record.values[i].trim(),
  ];
  final sourceKey = ids.length == 1
      ? 'uid:${ids.single}'
      : 'content:${_fingerprint(jsonEncode(record.values))}';
  if (ids.length > 1) issues.add('源标识有多个候选，不能安全匹配更新');
  return SmartImportRow(
    course: CsvCourseRow(
      line: record.line,
      name: name,
      weekday: day,
      periods: periods,
      weeks: weeks,
      teacher: teacher,
      room: room,
    ),
    date: date,
    startMinute: start,
    endMinute: end,
    sourceKey: sourceKey,
    raw: record.raw,
    issues: issues,
    exactDetails: escapedColumn >= 0,
  );
}

bool _validPeriodExpression(String value) {
  final s = value
      .replaceAll(RegExp(r'[\s第节课]'), '')
      .replaceAll(RegExp('[～~—–－至]'), '-');
  final match = RegExp(r'^(\d+)(?:-(\d+))?$').firstMatch(s);
  if (match == null) return !RegExp(r'\d').hasMatch(s) && s.isNotEmpty;
  final a = int.parse(match[1]!), b = int.parse(match[2] ?? match[1]!);
  return a >= 1 && b >= a && b <= 60;
}

Map<String, String> _compound(String input) {
  final out = <String, String>{};
  final lines = input
      .replaceAll('\r\n', '\n')
      .split(RegExp(r'\n|[|｜]'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  final names = <String>[];
  for (final line in lines) {
    final label = RegExp(
      r'^(教师|老师|teacher|地点|教室|location|room|周次|教学周|weeks|节次|课时|periods)\s*[:：]\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(line);
    if (label != null) {
      final tag = label[1]!.toLowerCase();
      final key = ['教师', '老师', 'teacher'].contains(tag)
          ? 'teacher'
          : ['地点', '教室', 'location', 'room'].contains(tag)
          ? 'room'
          : ['周次', '教学周', 'weeks'].contains(tag)
          ? 'weeks'
          : 'periods';
      out[key] = label[2]!;
      continue;
    }
    final compact = RegExp(
      r'^((?:第)?\d+[\d\s\-～~至、,，;；单双()（）]*周(?:[单双]周?)?)\s*[（(\[]\s*((?:第)?\d+(?:[-～~至]\d+)?节)\s*[）)\]]$',
    ).firstMatch(line);
    if (compact != null) {
      out['weeks'] = compact[1]!;
      out['periods'] = compact[2]!;
      continue;
    }
    if (names.isNotEmpty && RegExp(r'^.{1,20}(?:老师|教师)$').hasMatch(line)) {
      out['teacher'] = line;
      continue;
    }
    if (names.isNotEmpty &&
        (RegExp(r'^[A-Za-z]\d{3,5}(?:教室)?$').hasMatch(line) ||
            RegExp(r'^.{0,30}(?:楼|教室|机房|实验室).*$').hasMatch(line))) {
      out['room'] = line;
      continue;
    }
    if (RegExp(r'^(?:第)?\d+(?:[-～~至、,，;；\d单双()（）\s]*\d)?(?:周)(?:[单双]周?)?$')
            .hasMatch(line) ||
        RegExp(r'^\d+-\d+[单双]周$').hasMatch(line)) {
      out['weeks'] = line;
      continue;
    }
    if (RegExp(r'^(?:第)?\d+(?:[-～~至]\d+)?节$').hasMatch(line)) {
      out['periods'] = line;
      continue;
    }
    names.add(line);
  }
  if (names.isNotEmpty) out['name'] = names.join('\n');
  return out;
}

List<String> _gridBlocks(String cell) {
  final result = <String>[];
  for (final block in cell.split(RegExp(r'\n\s*\n|\s*\|\|\s*'))) {
    var lines = <String>[];
    var hasWeeks = false, hasName = false;
    for (final line in block.split('\n')) {
      final incoming = _compound(line);
      if (hasWeeks &&
          hasName &&
          incoming['name'] != null &&
          !RegExp(
            r'^(?:教师|老师|地点|教室|teacher|room|location)\s*[:：]|(?:老师|教师)$|^[A-Za-z]\d{3,5}$',
            caseSensitive: false,
          ).hasMatch(line.trim())) {
        result.add(lines.join('\n'));
        lines = [];
        hasWeeks = false;
        hasName = false;
      }
      lines.add(line);
      hasWeeks = hasWeeks || incoming['weeks'] != null;
      hasName = hasName || incoming['name'] != null;
    }
    if (lines.any((s) => s.trim().isNotEmpty)) result.add(lines.join('\n'));
  }
  return result;
}

class _MergeRange {
  const _MergeRange(this.left, this.top, this.right, this.bottom);
  final int left, top, right, bottom;
}

_MergeRange? _mergeRange(String text) {
  final m = RegExp(
    r'^([A-Z]+)(\d+):([A-Z]+)(\d+)$',
    caseSensitive: false,
  ).firstMatch(text);
  if (m == null) return null;
  int column(String value) {
    var n = 0;
    for (final c in value.toUpperCase().codeUnits) {
      n = n * 26 + c - 64;
    }
    return n - 1;
  }

  final range = _MergeRange(
    column(m[1]!),
    int.parse(m[2]!),
    column(m[3]!),
    int.parse(m[4]!),
  );
  if (range.left > range.right ||
      range.top > range.bottom ||
      range.bottom > 1000 ||
      range.right >= 128) {
    return null;
  }
  return range;
}

List<SmartImportRow> _gridRows(
  List<String> headers,
  List<_TableRecord> data,
  Map<int, int> days,
  List<String> mergeTexts,
  List<_TableRecord> all,
  List<String> notes,
) {
  final rows = <SmartImportRow>[], merges = <_MergeRange>[];
  for (final text in mergeTexts) {
    final m = _mergeRange(text);
    if (m == null) {
      notes.add('无法识别合并单元格范围$text，请核对');
    } else {
      merges.add(m);
    }
  }
  final labelColumn =
      [
        for (var i = 0; i < headers.length; i++)
          if (!days.containsKey(i)) i,
      ].firstOrNull ??
      0;
  for (final record in data) {
    String at(int i) => i < record.values.length ? record.values[i].trim() : '';
    final label = at(labelColumn);
    final clocks = RegExp(r'^(\d{1,2}:\d{2})\s*[-~～—–至]\s*(\d{1,2}:\d{2})$')
        .firstMatch(label);
    for (final entry in days.entries) {
      final cell = at(entry.key);
      if (cell.isEmpty) continue;
      final subordinate = merges.any(
        (m) =>
            entry.key >= m.left &&
            entry.key <= m.right &&
            record.line >= m.top &&
            record.line <= m.bottom &&
            (entry.key != m.left || record.line != m.top),
      );
      var periodLabel = clocks == null ? label : '';
      final mergeIssues = <String>[
        if (subordinate) '合并单元格的从属位置仍有源内容，请核对，不能静默覆盖',
      ];
      for (final m in merges.where(
        (m) => m.left == entry.key && m.top == record.line,
      )) {
        if (m.left != m.right) {
          mergeIssues.add('合并单元格横跨多个星期，无法确定每一天是否上课');
          continue;
        }
        if (m.bottom > m.top) {
          final covered = [
            for (final r in all)
              if (r.line >= m.top &&
                  r.line <= m.bottom &&
                  labelColumn < r.values.length)
                r.values[labelColumn].trim(),
          ];
          final nums = covered
              .map((s) => int.tryParse(s.replaceAll(RegExp(r'[第节\s]'), '')))
              .toList();
          if (nums.length == m.bottom - m.top + 1 &&
              nums.every((n) => n != null) &&
              List.generate(
                nums.length,
                (i) => nums[i] == nums.first! + i,
              ).every((v) => v)) {
            periodLabel = '${nums.first}-${nums.last}';
          } else {
            mergeIssues.add('纵向合并的节次无法可靠恢复，请核对');
          }
        }
      }
      final blocks = _gridBlocks(cell);
      for (final block in blocks.where((s) => s.trim().isNotEmpty)) {
        final compound = _compound(block), name = compound['name'] ?? '';
        final values = [
          name,
          entry.value.toString(),
          compound['periods'] ?? periodLabel,
          compound['weeks'] ?? '',
          compound['teacher'] ?? '',
          compound['room'] ?? '',
          clocks?[1] ?? '',
          clocks?[2] ?? '',
        ];
        final row = _listRow(
          _TableRecord(record.line, values, block),
          ['课程名称', '星期', '节次', '教学周', '教师', '地点', '开始时间', '结束时间'],
          {
            'name': 0,
            'weekday': 1,
            'periods': 2,
            'weeks': 3,
            'teacher': 4,
            'room': 5,
            'startTime': 6,
            'endTime': 7,
          },
          null,
        );
        rows.add(
          row.copyWith(
            raw: cell,
            sourceKey:
                'content:${_fingerprint('${entry.value}|$periodLabel|$block')}',
            issues: [...row.issues, ...mergeIssues],
          ),
        );
        if (rows.length > 500) throw const FormatException('网格课程超过500条，请拆分文件');
      }
    }
  }
  return rows;
}
