import '../domain/calendar.dart';
import '../domain/csv_import.dart';
import '../domain/models.dart';
import '../domain/occurrence_resolver.dart';
import 'import_document.dart';

/// A presentation grouping keeps the original source indices as edit identities.
class ImportCourseGroup {
  ImportCourseGroup(this.id, this.name, this.indices, this.problemIndices);
  final String id, name;
  final List<int> indices, problemIndices;
  bool get hasProblems => problemIndices.isNotEmpty;

  static List<ImportCourseGroup> collect(
    List<SmartImportRow> rows,
    List<List<String>> issues,
  ) {
    final groups = <String, List<int>>{};
    for (var i = 0; i < rows.length; i++) {
      final name = rows[i].course.name.trim().replaceAll(RegExp(r'\s+'), ' ');
      groups.putIfAbsent(name.isEmpty ? '未命名#$i' : name, () => []).add(i);
    }
    final result = <ImportCourseGroup>[];
    for (final entry in groups.entries) {
      final problem = entry.value
          .where((i) => rows[i].included && issues[i].isNotEmpty)
          .toList();
      final problemSet = problem.toSet();
      final ordered = [
        ...problem,
        ...entry.value.where((i) => !problemSet.contains(i)),
      ];
      result.add(
        ImportCourseGroup(
          entry.key,
          rows[entry.value.first].course.name.trim().isEmpty
              ? '待确认课程名称'
              : rows[entry.value.first].course.name.trim(),
          ordered,
          problem,
        ),
      );
    }
    // Stable order among groups of equal status, so checking one group has a
    // predictable effect and does not change the identity of a source row.
    return [
      ...result.where((g) => g.hasProblems),
      ...result.where((g) => !g.hasProblems),
    ];
  }
}

class ImportPreviewEntry {
  const ImportPreviewEntry({
    required this.index,
    required this.name,
    required this.day,
    required this.label,
    required this.sort,
    required this.room,
    required this.weeks,
    this.date,
    this.problem = false,
  });
  final int index, day, sort;
  final String name, label, room;
  final Set<int> weeks;
  final CalendarDate? date;
  final bool problem;
}

/// Source-only preview: no default semester, date, or clock is invented to make
/// an incomplete file fit a timetable. Calculation is bounded by source rows.
class ImportPreviewData {
  ImportPreviewData({
    required this.entries,
    required this.options,
    required this.initialWeek,
    required this.term,
    required this.dateMonday,
    this.archive,
  });
  final List<ImportPreviewEntry> entries;
  final List<int> options;
  final int initialWeek;
  final TeachingTerm? term;
  final CalendarDate? dateMonday;
  final ScheduleSnapshot? archive;

  factory ImportPreviewData.fromRows(
    List<SmartImportRow> rows, {
    TeachingTerm? term,
    List<PeriodSlot> periods = const [],
    List<List<String>> issues = const [],
  }) {
    final dates =
        rows
            .where((r) => r.included && r.date != null)
            .map((r) => r.date!)
            .toList()
          ..sort();
    final dateMonday =
        dates.isEmpty || rows.any((r) => r.included && r.date == null)
        ? null
        : dates.first.addDays(1 - dates.first.weekday);
    final entries = <ImportPreviewEntry>[];
    final sourceWeeks = <int>{};
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      if (!r.included) continue;
      final c = r.course;
      var day = 0;
      try {
        day = r.date?.weekday ?? CsvImport.weekday(c.weekday);
      } on FormatException {
        /* shown as unplaced */
      }
      final weeks = <int>{};
      if (r.date != null) {
        final week =
            term?.weekOf(r.date!) ??
            (term == null && dateMonday != null
                ? r.date!.daysSince(dateMonday) ~/ 7 + 1
                : null);
        if (week != null) weeks.add(week);
      } else {
        try {
          weeks.addAll(
            CsvImport.weeks(
              c.weeks,
              term?.totalWeeks ?? 60,
            ).weeksThrough(term?.totalWeeks ?? 60),
          );
        } on FormatException {
          /* no guessed teaching weeks */
        }
      }
      sourceWeeks.addAll(weeks);
      var label = c.periods.isEmpty
          ? '时间待核对'
          : (RegExp(r'^\d+(?:[-–~]\d+)?$').hasMatch(c.periods)
                ? '第${c.periods}节'
                : c.periods);
      var sort =
          2000 +
          (int.tryParse(RegExp(r'\d+').firstMatch(c.periods)?.group(0) ?? '') ??
              999);
      if (r.startMinute != null &&
          r.endMinute != null &&
          r.startMinute! >= 0 &&
          r.endMinute! <= 1440 &&
          r.endMinute! > r.startMinute!) {
        label = '${formatClock(r.startMinute!)}–${formatClock(r.endMinute!)}';
        sort = r.startMinute!;
      } else if (periods.isNotEmpty) {
        try {
          final slots = CsvImport.periods(c.periods, periods);
          label =
              '${formatClock(slots.first.startMinute)}–${formatClock(slots.last.endMinute)}';
          sort = slots.first.startMinute;
        } on FormatException {
          /* original period remains visible */
        }
      }
      entries.add(
        ImportPreviewEntry(
          index: i,
          name: c.name.trim().isEmpty ? '待确认名称' : c.name.trim(),
          day: day,
          label: label,
          sort: sort,
          room: c.room,
          weeks: weeks,
          date: r.date,
          problem: i < issues.length && issues[i].isNotEmpty,
        ),
      );
    }
    final validWeeks =
        entries
            .where((e) => e.day >= 1 && e.day <= 7)
            .expand((e) => e.weeks)
            .toSet()
            .toList()
          ..sort();
    final options = term != null
        ? List.generate(term.totalWeeks, (i) => i + 1)
        : (sourceWeeks.toList()..sort());
    if (options.isEmpty) options.add(1);
    return ImportPreviewData(
      entries: entries,
      options: options,
      initialWeek: validWeeks.isEmpty ? options.first : validWeeks.first,
      term: term,
      dateMonday: dateMonday,
    );
  }

  factory ImportPreviewData.fromArchive(ScheduleSnapshot snapshot) {
    // Resolve once per imported archive, including cancellations and moves.
    // Switching preview weeks only filters this cached presentation data.
    final all = OccurrenceResolver(snapshot).allOccurrences();
    final entries = all.map((e) {
      final week = snapshot.term!.weekOf(e.actualDate);
      return ImportPreviewEntry(
        index: -1,
        name: e.title,
        day: e.actualDate.weekday,
        label: '${formatClock(e.startMinute)}–${formatClock(e.endMinute)}',
        sort: e.startMinute,
        room: e.room ?? '',
        weeks: {?week},
        date: e.actualDate,
      );
    }).toList();
    final initial = entries.expand((e) => e.weeks).firstOrNull ?? 1;
    return ImportPreviewData(
      entries: entries,
      options: List.generate(snapshot.term!.totalWeeks, (i) => i + 1),
      initialWeek: initial,
      term: snapshot.term,
      dateMonday: null,
      archive: snapshot,
    );
  }

  List<ImportPreviewEntry> forWeek(int week) {
    return entries
        .where((e) => e.weeks.contains(week) && e.day >= 1 && e.day <= 7)
        .toList();
  }

  List<ImportPreviewEntry> get unplaced =>
      entries.where((e) => e.day < 1 || e.day > 7 || e.weeks.isEmpty).toList();
  String weekLabel(int week) {
    if (term != null) return '第 $week / ${term!.totalWeeks} 教学周';
    if (entries.isNotEmpty &&
        entries.every((e) => e.date != null) &&
        dateMonday != null) {
      final start = dateMonday!.addDays((week - 1) * 7);
      return '${start.iso} 至 ${start.addDays(6).iso.substring(5)}';
    }
    return '预览第 $week 周 · 文件周次';
  }
}
