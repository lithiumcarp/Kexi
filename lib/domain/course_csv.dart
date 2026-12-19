import 'dart:convert';

import 'calendar.dart';
import 'csv_import.dart';
import 'models.dart';
import 'occurrence_resolver.dart';

/// Editable, resolved teaching arrangements. Full identity and change history
/// belong to CsvBackup. Identical weekly meetings share a row with exact weeks.
class CourseCsv {
  static String encode(ScheduleSnapshot snapshot) {
    snapshot.validate();
    final term = snapshot.term;
    if (term == null) throw const FormatException('请先设置校历');
    final occurrences = OccurrenceResolver(snapshot).allOccurrences();
    if (occurrences.isEmpty) throw const FormatException('当前课表没有可导出的课程安排');
    final groups = <String, List<ResolvedOccurrence>>{};
    for (final item in occurrences) {
      final week = term.weekOf(item.actualDate);
      final key = jsonEncode([
        item.courseId,
        item.actualDate.weekday,
        item.startMinute,
        item.endMinute,
        item.teacher,
        item.room,
        if (week == null) item.actualDate.iso,
      ]);
      groups.putIfAbsent(key, () => []).add(item);
    }
    if (groups.length > CsvImport.maxRows) {
      throw const FormatException('课程安排超过500行，请使用完整备份导出');
    }
    final slots = [...snapshot.periods]
      ..sort((a, b) => a.order.compareTo(b.order));
    final rows = <List<String>>[
      ['首周日期', term.firstMonday.iso],
      ['总教学周数', '${term.totalWeeks}'],
      ['节次', '开始时间', '结束时间'],
      for (var index = 0; index < slots.length; index++)
        [
          '第${index + 1}节',
          formatClock(slots[index].startMinute),
          formatClock(slots[index].endMinute),
        ],
      ['课程名称', '星期', '开始时间', '结束时间', '教学周', '日期', '教师', '地点', '课汐转义字段'],
    ];
    final ordered = groups.values.toList()
      ..sort((a, b) {
        final day = a.first.actualDate.weekday.compareTo(
          b.first.actualDate.weekday,
        );
        if (day != 0) return day;
        final time = a.first.startMinute.compareTo(b.first.startMinute);
        return time != 0 ? time : a.first.title.compareTo(b.first.title);
      });
    for (final items in ordered) {
      final first = items.first;
      final week = term.weekOf(first.actualDate);
      final weeks =
          items
              .map((item) => term.weekOf(item.actualDate))
              .whereType<int>()
              .toList()
            ..sort();
      final row = [
        first.title,
        '${first.actualDate.weekday}',
        formatClock(first.startMinute),
        formatClock(first.endMinute),
        weeks.join(';'),
        week == null ? first.actualDate.iso : '',
        first.teacher ?? '',
        first.room ?? '',
      ];
      final escaped = <int>[];
      for (final index in [0, 6, 7]) {
        if (RegExp(r'^[\s\u0000-\u0020]*[=+@\-]').hasMatch(row[index])) {
          row[index] = "'${row[index]}";
          escaped.add(index);
        }
      }
      rows.add([...row, escaped.join('|')]);
    }
    String cell(String value) => value.contains(RegExp('[,"\r\n]'))
        ? '"${value.replaceAll('"', '""')}"'
        : value;
    if (rows.any(
      (row) =>
          row.any((cell) => cell.runes.length > 512 || cell.contains('\u0000')),
    )) {
      throw const FormatException('课程文字超过CSV导入限制，请精简后重试或使用完整备份');
    }
    final csv =
        '${rows.map((row) => row.map(cell).join(',')).join('\r\n')}\r\n';
    if (utf8.encode(csv).length + 3 > 2 * 1024 * 1024) {
      throw const FormatException('课程CSV超过2MB，请使用完整备份导出');
    }
    return csv;
  }
}
