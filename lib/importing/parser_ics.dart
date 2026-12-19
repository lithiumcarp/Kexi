part of 'import_document.dart';

class _IcsProperty {
  const _IcsProperty(this.value, this.params);
  final String value;
  final Map<String, String> params;
}

class _IcsEvent {
  _IcsEvent(this.line, this.raw, this.properties, this.issues);
  final int line;
  final String raw;
  final Map<String, List<_IcsProperty>> properties;
  final List<String> issues;
  _IcsProperty? one(String key) => properties[key]?.firstOrNull;
  String value(String key) => one(key)?.value ?? '';
  String get uid => _icsText(value('UID'));
  int get sequence => int.tryParse(value('SEQUENCE')) ?? 0;
}

String _icsText(String input) => input.replaceAllMapped(
  RegExp(r'\\([nN,;\\])'),
  (m) => m[1]!.toLowerCase() == 'n' ? '\n' : m[1]!,
);

class _IcsStamp {
  const _IcsStamp(this.school, this.floating);
  // UTC DateTime used only as a timezone-free arithmetic container for Shanghai.
  final DateTime school;
  final bool floating;
  CalendarDate get date => CalendarDate(school.year, school.month, school.day);
  int get minute => school.hour * 60 + school.minute;
  String get identity =>
      '${school.year.toString().padLeft(4, '0')}${school.month.toString().padLeft(2, '0')}${school.day.toString().padLeft(2, '0')}T${school.hour.toString().padLeft(2, '0')}${school.minute.toString().padLeft(2, '0')}00';
}

_IcsStamp _stamp(_IcsProperty property, List<String> notes) {
  final value = property.value.trim();
  if (property.params['VALUE'] == 'DATE' ||
      RegExp(r'^\d{8}$').hasMatch(value)) {
    throw const FormatException('全天事件需要指定具体上课时间');
  }
  if (property.params['VALUE'] != null &&
      property.params['VALUE'] != 'DATE-TIME') {
    throw const FormatException('不支持此ICS日期值类型');
  }
  final m = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z)?$')
      .firstMatch(value);
  if (m == null) throw const FormatException('ICS日期时间格式无法识别');
  final year = int.parse(m[1]!),
      month = int.parse(m[2]!),
      day = int.parse(m[3]!),
      hour = int.parse(m[4]!),
      minute = int.parse(m[5]!),
      second = int.parse(m[6]!);
  CalendarDate(year, month, day);
  if (hour > 23 || minute > 59 || second > 59) {
    throw const FormatException('ICS时间无效');
  }
  if (second != 0) throw const FormatException('ICS包含秒，当前课程时间须精确到整分钟，请核对');
  final tz = property.params['TZID'];
  if (tz != null && !['Asia/Shanghai', 'UTC', 'Etc/UTC', 'GMT'].contains(tz)) {
    throw FormatException('暂不支持时区$tz，不能自动换算，请核对');
  }
  if (tz != null && m[7] != null) {
    throw const FormatException('UTC时间不能同时指定TZID');
  }
  final utc = m[7] != null || ['UTC', 'Etc/UTC', 'GMT'].contains(tz);
  final floating = !utc && tz == null;
  if (floating && !notes.any((n) => n.contains('本地'))) {
    notes.add('ICS未指定时区的时间按学校本地钟点保留；UTC时间换算为Asia/Shanghai');
  }
  final wall = DateTime.utc(year, month, day, hour, minute);
  return _IcsStamp(utc ? wall.add(const Duration(hours: 8)) : wall, floating);
}

List<_IcsEvent> _readIcs(String text) {
  if (!RegExp(r'END:VCALENDAR\s*$', caseSensitive: false).hasMatch(text)) {
    throw const FormatException('ICS日历未完整结束');
  }
  final physical = text.split(RegExp(r'\r\n|\r|\n'));
  final offsets = <int>[
    0,
    for (final newline in RegExp(r'\r\n|\r|\n').allMatches(text)) newline.end,
  ];
  final logical = <(int, String)>[];
  for (var i = 0; i < physical.length; i++) {
    final line = physical[i];
    if (line.startsWith(' ') || line.startsWith('\t')) {
      if (logical.isEmpty) throw const FormatException('ICS折行格式无效');
      final previous = logical.removeLast();
      logical.add((previous.$1, previous.$2 + line.substring(1)));
    } else {
      logical.add((i + 1, line));
    }
  }
  final events = <_IcsEvent>[];
  Map<String, List<_IcsProperty>>? props;
  var start = 0, depth = 0;
  var issues = <String>[];
  for (final item in logical) {
    final upper = item.$2.toUpperCase();
    if (upper == 'BEGIN:VEVENT') {
      if (props != null) throw const FormatException('ICS事件嵌套无效');
      props = {};
      start = item.$1;
      issues = [];
      depth = 0;
      continue;
    }
    if (props == null) continue;
    if (upper == 'END:VEVENT') {
      if (depth != 0) issues.add('ICS嵌套组件未结束');
      final raw = text.substring(
        offsets[start - 1],
        offsets[item.$1 - 1] + physical[item.$1 - 1].length,
      );
      events.add(_IcsEvent(start, raw, props, issues));
      props = null;
      if (events.length > 500) throw const FormatException('ICS源事件超过500条');
      continue;
    }
    if (upper.startsWith('BEGIN:')) {
      depth++;
      continue;
    }
    if (upper.startsWith('END:')) {
      depth--;
      continue;
    }
    if (depth > 0) continue;
    if (item.$2.trim().isEmpty) continue;
    final colon = item.$2.indexOf(':');
    if (colon < 1) {
      issues.add('ICS属性缺少冒号');
      continue;
    }
    final names = item.$2.substring(0, colon).split(';'),
        key = names.first.toUpperCase();
    final params = <String, String>{};
    for (final p in names.skip(1)) {
      final equals = p.indexOf('=');
      if (equals <= 0) {
        issues.add('ICS属性参数无效');
        continue;
      }
      params[p.substring(0, equals).toUpperCase()] = p
          .substring(equals + 1)
          .replaceAll(RegExp(r'^"|"$'), '');
    }
    props
        .putIfAbsent(key, () => [])
        .add(_IcsProperty(item.$2.substring(colon + 1), params));
  }
  if (props != null) throw const FormatException('ICS事件未完整结束');
  if (events.isEmpty) throw const FormatException('ICS中没有课程事件');
  return events;
}

int _icsDuration(_IcsEvent event, _IcsStamp start, List<String> notes) {
  if (event.one('DTEND') != null && event.one('DURATION') != null) {
    throw const FormatException('ICS同时给出DTEND和DURATION，请核对');
  }
  final dtend = event.one('DTEND');
  if (dtend != null) {
    final end = _stamp(dtend, notes);
    if (end.floating != start.floating) {
      throw const FormatException('ICS起止时间时区类型不一致');
    }
    final duration = end.school.difference(start.school).inMinutes;
    if (duration <= 0) throw const FormatException('ICS结束时间必须晚于开始时间');
    return duration;
  }
  final match = RegExp(r'^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$')
      .firstMatch(event.value('DURATION'));
  if (match == null || match.group(0) == 'P' || match.group(0) == 'PT') {
    throw const FormatException('ICS缺少完整结束时间或可识别的DURATION');
  }
  final seconds = int.parse(match[4] ?? '0');
  if (seconds % 60 != 0) throw const FormatException('ICS时长包含秒，请核对整分钟时间');
  final minutes =
      int.parse(match[1] ?? '0') * 1440 +
      int.parse(match[2] ?? '0') * 60 +
      int.parse(match[3] ?? '0') +
      seconds ~/ 60;
  if (minutes <= 0) throw const FormatException('ICS时长须大于0');
  return minutes;
}

const _icsDays = {
  'MO': 1,
  'TU': 2,
  'WE': 3,
  'TH': 4,
  'FR': 5,
  'SA': 6,
  'SU': 7,
};

List<_IcsStamp> _recurrences(
  _IcsEvent event,
  _IcsStamp start,
  List<String> notes,
) {
  final result = <_IcsStamp>[start];
  if (event.one('EXRULE') != null) {
    throw const FormatException('暂不支持EXRULE，请转换为明确日期后导入');
  }
  if ((event.properties['RRULE']?.length ?? 0) > 1) {
    throw const FormatException('同一事件包含多个RRULE，需核对');
  }
  final raw = event.value('RRULE');
  if (raw.isNotEmpty) {
    final rule = <String, String>{};
    for (final part in raw.split(';')) {
      final kv = part.split('=');
      if (kv.length != 2 || rule.containsKey(kv.first.toUpperCase())) {
        throw const FormatException('重复规则格式无效');
      }
      rule[kv.first.toUpperCase()] = kv.last.toUpperCase();
    }
    if (rule['FREQ'] != 'WEEKLY' ||
        rule.keys.any(
          (k) => ![
            'FREQ',
            'COUNT',
            'UNTIL',
            'INTERVAL',
            'BYDAY',
            'WKST',
          ].contains(k),
        )) {
      throw const FormatException('暂仅支持有界的每周重复规则，此规则需要核对');
    }
    if (rule['COUNT'] == null && rule['UNTIL'] == null) {
      throw const FormatException('无限重复事件需先指定结束日期或次数');
    }
    if (rule['COUNT'] != null && rule['UNTIL'] != null) {
      throw const FormatException('重复规则不能同时指定COUNT和UNTIL');
    }
    final count = rule['COUNT'] == null ? null : int.tryParse(rule['COUNT']!);
    if (rule['COUNT'] != null && (count == null || count < 1)) {
      throw const FormatException('ICS重复次数无效');
    }
    if (count != null && count > 500) {
      throw const FormatException('ICS事件展开超过500条，请缩小范围');
    }
    final interval = int.tryParse(rule['INTERVAL'] ?? '1');
    if (interval == null || interval < 1 || interval > 520) {
      throw const FormatException('ICS重复间隔无效或超过限制');
    }
    final wkst = _icsDays[rule['WKST'] ?? 'MO'];
    if (wkst == null) throw const FormatException('ICS每周起始日无法识别');
    final days = rule['BYDAY'] == null
        ? {start.school.weekday}
        : rule['BYDAY']!.split(',').map((s) => _icsDays[s]).toSet();
    if (days.contains(null) ||
        days.isEmpty ||
        !days.contains(start.school.weekday)) {
      throw const FormatException('ICS星期规则含序号或与DTSTART不一致，请核对');
    }
    DateTime? until;
    if (rule['UNTIL'] != null) {
      final rawUntil = rule['UNTIL']!;
      final startProperty = event.one('DTSTART')!;
      // UNTIL without Z uses the same wall clock as DTSTART only for floating input.
      if (!start.floating && !rawUntil.endsWith('Z')) {
        throw const FormatException('带时区的重复事件UNTIL应为UTC，请核对');
      }
      until = _stamp(
        _IcsProperty(
          rawUntil,
          start.floating || rawUntil.endsWith('Z') ? {} : startProperty.params,
        ),
        notes,
      ).school;
      if (until.isBefore(start.school)) {
        throw const FormatException('ICS重复结束早于开始时间');
      }
      if (until.difference(start.school).inDays > 3660) {
        throw const FormatException('ICS重复日期范围超过10年，请缩小范围');
      }
    }
    final weekStart = start.school.subtract(
      Duration(days: (start.school.weekday - wkst + 7) % 7),
    );
    var satisfied = count == 1;
    for (var offset = 1; offset <= 3660 && !satisfied; offset++) {
      final candidate = start.school.add(Duration(days: offset));
      if (until != null && candidate.isAfter(until)) {
        satisfied = true;
        break;
      }
      final week = candidate.difference(weekStart).inDays ~/ 7;
      if (week % interval == 0 && days.contains(candidate.weekday)) {
        result.add(_IcsStamp(candidate, start.floating));
        if (result.length > 500) {
          throw const FormatException('ICS事件展开超过500条，请缩小范围');
        }
        if (count != null && result.length >= count) satisfied = true;
      }
    }
    if (!satisfied) throw const FormatException('ICS重复范围超出安全展开限制，请缩小范围');
  }
  for (final prop in event.properties['RDATE'] ?? <_IcsProperty>[]) {
    for (final value in prop.value.split(',')) {
      result.add(_stamp(_IcsProperty(value, prop.params), notes));
      if (result.length > 1000) throw const FormatException('ICS附加日期过多');
    }
  }
  final excluded = <String>{};
  for (final prop in event.properties['EXDATE'] ?? <_IcsProperty>[]) {
    for (final value in prop.value.split(',')) {
      excluded.add(_stamp(_IcsProperty(value, prop.params), notes).identity);
    }
  }
  final unique = {
    for (final stamp in result)
      if (!excluded.contains(stamp.identity)) stamp.identity: stamp,
  };
  return unique.values.toList()..sort((a, b) => a.school.compareTo(b.school));
}

SmartImportRow _icsRow(
  _IcsEvent event,
  _IcsStamp? start,
  int? duration,
  String key,
  List<String> issues, {
  _IcsEvent? defaults,
}) {
  String text(String key) {
    final value = event.value(key);
    return _icsText(value.isEmpty ? defaults?.value(key) ?? '' : value);
  }

  var name = text('SUMMARY');
  if (name.trim().isEmpty) issues.add('ICS缺少课程名称SUMMARY');
  int? end;
  if (start != null && duration != null) {
    final endTime = start.school.add(Duration(minutes: duration));
    if (CalendarDate(endTime.year, endTime.month, endTime.day) != start.date) {
      if (endTime.hour == 0 && endTime.minute == 0 && duration < 1440) {
        end = 1440;
      } else {
        issues.add('ICS跨天事件无法直接表示，请拆分日期和时间');
      }
    } else {
      end = start.minute + duration;
    }
  }
  final description = text('DESCRIPTION');
  final compound = _compound(description);
  final teacher = compound['teacher'] ?? '';
  return SmartImportRow(
    course: CsvCourseRow(
      line: event.line,
      name: name,
      weekday: start?.date.weekday.toString() ?? '',
      periods: '',
      weeks: '',
      teacher: teacher,
      room: text('LOCATION'),
    ),
    startMinute: start?.minute,
    endMinute: end,
    date: start?.date,
    sourceKey: key,
    raw: event.raw,
    issues: List.unmodifiable(issues),
  );
}

SmartImportDocument _parseIcs(SmartImportRequest request, String text) {
  final events = _readIcs(text),
      notes = <String>['UTC事件换算为Asia/Shanghai；明确日期保持原发生日期，不推断第一教学周'];
  final rows = <SmartImportRow>[], masters = <_IcsEvent>[];
  final overrides = <String, _IcsEvent>{}, used = <String>{};
  final allKeys = <String, int>{};
  for (final event in events) {
    if (event.one('RECURRENCE-ID') == null) {
      masters.add(event);
      continue;
    }
    try {
      final rid = event.one('RECURRENCE-ID')!;
      if (rid.params.containsKey('RANGE')) {
        throw const FormatException('暂不支持RECURRENCE-ID的RANGE范围变动');
      }
      if (event.uid.isEmpty) throw const FormatException('ICS例外缺少UID，无法匹配原课次');
      final stamp = _stamp(rid, notes), key = '${event.uid}@${stamp.identity}';
      final previous = overrides[key];
      if (previous == null || event.sequence > previous.sequence) {
        overrides[key] = event;
      } else if (event.sequence == previous.sequence) {
        throw const FormatException('同一ICS例外含相同修订的多个版本');
      }
    } catch (e) {
      rows.add(
        _icsRow(event, null, null, 'content:${_fingerprint(event.raw)}', [
          ...event.issues,
          _errorMessage(e),
        ]),
      );
    }
  }
  for (final event in masters) {
    final issues = [...event.issues];
    for (final key in ['DTSTART', 'DTEND', 'DURATION', 'SUMMARY', 'UID']) {
      if ((event.properties[key]?.length ?? 0) > 1) {
        issues.add('ICS属性$key重复，请核对');
      }
    }
    _IcsStamp? start;
    int? duration;
    try {
      final prop = event.one('DTSTART');
      if (prop == null) throw const FormatException('ICS缺少DTSTART');
      start = _stamp(prop, notes);
      duration = _icsDuration(event, start, notes);
      final occurrences = _recurrences(event, start, notes);
      if (event.value('STATUS').toUpperCase() == 'CANCELLED') {
        rows.add(
          _icsRow(
            event,
            start,
            duration,
            'ics:${event.uid}@${start.identity}',
            [...issues, '来源事件已取消，请确认排除或处理已有安排'],
          ),
        );
        continue;
      }
      if (occurrences.isEmpty) {
        rows.add(
          _icsRow(
            event,
            start,
            duration,
            'ics:${event.uid}@${start.identity}',
            [...issues, '重复事件全部被EXDATE排除，请确认排除该源事件'],
          ),
        );
        continue;
      }
      for (final occurrence in occurrences) {
        final identity = '${event.uid}@${occurrence.identity}',
            override = overrides[identity];
        final sourceKey = event.uid.isEmpty
            ? 'content:${_fingerprint(event.raw)}@${occurrence.identity}'
            : 'ics:$identity';
        if (override != null) {
          used.add(identity);
          if (override.value('STATUS').toUpperCase() == 'CANCELLED') {
            notes.add('已按ICS取消例外排除$identity');
            continue;
          }
          final oi = [...issues, ...override.issues];
          _IcsStamp? actual;
          int? actualDuration;
          try {
            if (override.one('RRULE') != null ||
                override.one('RDATE') != null) {
              throw const FormatException('单次例外中含重复规则，需要核对');
            }
            actual = override.one('DTSTART') == null
                ? occurrence
                : _stamp(override.one('DTSTART')!, notes);
            actualDuration =
                (override.one('DTEND') != null ||
                    override.one('DURATION') != null)
                ? _icsDuration(override, actual, notes)
                : duration;
          } catch (e) {
            oi.add(_errorMessage(e));
          }
          rows.add(
            _icsRow(
              override,
              actual,
              actualDuration,
              sourceKey,
              oi,
              defaults: event,
            ),
          );
        } else {
          rows.add(
            _icsRow(event, occurrence, duration, sourceKey, [...issues]),
          );
        }
        if (rows.length > 500) {
          throw const FormatException('ICS展开后的安排超过500条，请拆分文件');
        }
      }
    } on FormatException catch (e) {
      if (e.message.contains('超过') ||
          e.message.contains('超出') ||
          e.message.contains('过多')) {
        rethrow;
      }
      rows.add(
        _icsRow(
          event,
          start,
          duration,
          event.uid.isEmpty
              ? 'content:${_fingerprint(event.raw)}'
              : 'ics:${event.uid}',
          [...issues, _errorMessage(e)],
        ),
      );
    } catch (e) {
      rows.add(
        _icsRow(event, start, duration, 'content:${_fingerprint(event.raw)}', [
          ...issues,
          _errorMessage(e),
        ]),
      );
    }
  }
  for (final entry in overrides.entries.where((e) => !used.contains(e.key))) {
    final event = entry.value,
        issues = [...event.issues, 'ICS例外没有匹配到原课次，请核对原事件或排除'];
    _IcsStamp? start;
    int? duration;
    try {
      if (event.one('DTSTART') != null) {
        start = _stamp(event.one('DTSTART')!, notes);
        duration = _icsDuration(event, start, notes);
      }
    } catch (e) {
      issues.add(_errorMessage(e));
    }
    rows.add(_icsRow(event, start, duration, 'ics:${entry.key}', issues));
  }
  for (var i = 0; i < rows.length; i++) {
    final key = rows[i].sourceKey, previous = allKeys[key];
    if (previous != null) {
      rows[previous] = rows[previous].copyWith(
        issues: [...rows[previous].issues, 'ICS源标识重复，请核对多个事件版本'],
      );
      rows[i] = rows[i].copyWith(
        issues: [...rows[i].issues, 'ICS源标识重复，请核对多个事件版本'],
      );
    } else {
      allKeys[key] = i;
    }
  }
  if (rows.length > 500) throw const FormatException('ICS展开后的安排超过500条，请拆分文件');
  rows.sort((a, b) {
    if (a.date == null || b.date == null) {
      return a.course.line.compareTo(b.course.line);
    }
    final date = a.date!.compareTo(b.date!);
    return date != 0
        ? date
        : (a.startMinute ?? 0).compareTo(b.startMinute ?? 0);
  });
  return SmartImportDocument(
    name: request.name,
    format: 'ics',
    rows: rows,
    notes: notes,
  );
}
