import 'dart:convert';

import '../domain/calendar.dart';
import '../domain/csv_backup.dart';
import '../domain/csv_import.dart';
import '../domain/models.dart';

part 'parser_table.dart';
part 'parser_ics.dart';

/// Serializable input for an isolate. Remembered mappings are revalidated.
class SmartImportRequest {
  const SmartImportRequest({
    required this.name,
    required this.text,
    this.mapping = const {},
    this.sheetIndex = 0,
  });
  final String name, text;
  final Map<String, int> mapping;
  final int sheetIndex;
  Map<String, Object?> toJson() => {
    'name': name,
    'text': text,
    'mapping': mapping,
    'sheetIndex': sheetIndex,
  };
  factory SmartImportRequest.fromJson(Map<String, dynamic> json) =>
      SmartImportRequest(
        name: json['name'] as String,
        text: json['text'] as String,
        mapping: (json['mapping'] as Map? ?? {}).map(
          (k, v) => MapEntry(k as String, (v as num).toInt()),
        ),
        sheetIndex: (json['sheetIndex'] as num?)?.toInt() ?? 0,
      );
}

class SmartImportRow {
  const SmartImportRow({
    required this.course,
    this.startMinute,
    this.endMinute,
    this.date,
    this.sourceKey = '',
    this.raw = '',
    this.issues = const [],
    this.exactDetails = false,
  });
  final CsvCourseRow course;
  final int? startMinute, endMinute;
  final CalendarDate? date;
  final String sourceKey, raw;
  final List<String> issues;
  final bool exactDetails;
  bool get included => course.included;
  SmartImportRow copyWith({
    CsvCourseRow? course,
    int? startMinute,
    int? endMinute,
    CalendarDate? date,
    String? sourceKey,
    String? raw,
    List<String>? issues,
    bool? included,
    bool clearStartMinute = false,
    bool clearEndMinute = false,
    bool clearDate = false,
  }) => SmartImportRow(
    course: included == null
        ? (course ?? this.course)
        : (course ?? this.course).copyWith(included: included),
    startMinute: clearStartMinute ? null : startMinute ?? this.startMinute,
    endMinute: clearEndMinute ? null : endMinute ?? this.endMinute,
    date: clearDate ? null : date ?? this.date,
    sourceKey: sourceKey ?? this.sourceKey,
    raw: raw ?? this.raw,
    issues: issues ?? this.issues,
    exactDetails: exactDetails,
  );
  Map<String, Object?> toJson() => {
    'course': {
      'line': course.line,
      'name': course.name,
      'weekday': course.weekday,
      'periods': course.periods,
      'weeks': course.weeks,
      'teacher': course.teacher,
      'room': course.room,
      'included': course.included,
      'reuseCourseId': course.reuseCourseId,
      'sourceError': course.sourceError,
    },
    'startMinute': startMinute,
    'endMinute': endMinute,
    'date': date?.iso,
    'sourceKey': sourceKey,
    'raw': raw,
    'issues': issues,
    'exactDetails': exactDetails,
  };
  factory SmartImportRow.fromJson(Map<String, dynamic> json) {
    final c = Map<String, dynamic>.from(json['course'] as Map);
    return SmartImportRow(
      course: CsvCourseRow(
        line: (c['line'] as num).toInt(),
        name: c['name'] as String,
        weekday: c['weekday'] as String,
        periods: c['periods'] as String,
        weeks: c['weeks'] as String,
        teacher: c['teacher'] as String? ?? '',
        room: c['room'] as String? ?? '',
        included: c['included'] as bool? ?? true,
        reuseCourseId: c['reuseCourseId'] as String?,
        sourceError: c['sourceError'] as String?,
      ),
      startMinute: (json['startMinute'] as num?)?.toInt(),
      endMinute: (json['endMinute'] as num?)?.toInt(),
      date: json['date'] == null
          ? null
          : CalendarDate.parse(json['date'] as String),
      sourceKey: json['sourceKey'] as String? ?? '',
      raw: json['raw'] as String? ?? '',
      issues: List<String>.from(json['issues'] as List? ?? []),
      exactDetails: json['exactDetails'] as bool? ?? false,
    );
  }
}

class SmartImportDocument {
  const SmartImportDocument({
    required this.name,
    required this.format,
    this.headers = const [],
    this.table = const [],
    this.rows = const [],
    this.mapping = const {},
    this.backup,
    this.firstMonday,
    this.totalWeeks,
    this.periods = const [],
    this.notes = const [],
    this.sheetNames = const [],
  });
  final String name, format;
  final List<String> headers;

  /// The selected raw data table, excluding header and metadata rows.
  final List<List<String>> table;
  final List<SmartImportRow> rows;
  final Map<String, int> mapping;
  final ScheduleSnapshot? backup;
  final CalendarDate? firstMonday;
  final int? totalWeeks;
  final List<PeriodSlot> periods;
  final List<String> notes, sheetNames;
  Map<String, Object?> toJson() => {
    'name': name,
    'format': format,
    'headers': headers,
    'table': table,
    'rows': rows.map((r) => r.toJson()).toList(),
    'mapping': mapping,
    'backup': backup == null ? null : CsvBackup.encode(backup!),
    'firstMonday': firstMonday?.iso,
    'totalWeeks': totalWeeks,
    'periods': periods
        .map(
          (p) => {
            'id': p.id,
            'label': p.label,
            'startMinute': p.startMinute,
            'endMinute': p.endMinute,
            'order': p.order,
            'session': p.session?.name,
          },
        )
        .toList(),
    'notes': notes,
    'sheetNames': sheetNames,
  };
  factory SmartImportDocument.fromJson(Map<String, dynamic> json) =>
      SmartImportDocument(
        name: json['name'] as String,
        format: json['format'] as String,
        headers: List<String>.from(json['headers'] as List? ?? []),
        table: (json['table'] as List? ?? [])
            .map((r) => List<String>.from(r as List))
            .toList(),
        rows: (json['rows'] as List? ?? [])
            .map(
              (r) =>
                  SmartImportRow.fromJson(Map<String, dynamic>.from(r as Map)),
            )
            .toList(),
        mapping: (json['mapping'] as Map? ?? {}).map(
          (k, v) => MapEntry(k as String, (v as num).toInt()),
        ),
        backup: json['backup'] == null
            ? null
            : CsvBackup.decode(json['backup'] as String),
        firstMonday: json['firstMonday'] == null
            ? null
            : CalendarDate.parse(json['firstMonday'] as String),
        totalWeeks: (json['totalWeeks'] as num?)?.toInt(),
        periods: (json['periods'] as List? ?? []).map((v) {
          final p = Map<String, dynamic>.from(v as Map);
          return PeriodSlot(
            id: p['id'] as String,
            label: p['label'] as String,
            startMinute: (p['startMinute'] as num).toInt(),
            endMinute: (p['endMinute'] as num).toInt(),
            order: (p['order'] as num).toInt(),
            session: p['session'] == null
                ? null
                : SchoolSession.values.byName(p['session'] as String),
          );
        }).toList(),
        notes: List<String>.from(json['notes'] as List? ?? []),
        sheetNames: List<String>.from(json['sheetNames'] as List? ?? []),
      );
}

SmartImportDocument parseSmartImport(SmartImportRequest request) {
  const maxWorkbookJsonBytes = 8 * 1024 * 1024;
  if (request.text.length > maxWorkbookJsonBytes) {
    throw const FormatException('文件数据超过8MB，请拆分后重新导入');
  }
  final text = request.text.replaceFirst(RegExp(r'^\uFEFF'), '');
  final structured = text.trimLeft().startsWith('{');
  final limit = structured ? maxWorkbookJsonBytes : CsvImport.maxBytes;
  if (text.length > limit || utf8.encode(text).length > limit) {
    throw FormatException(
      '文件${structured ? '表格数据' : ''}超过${limit ~/ 1024 ~/ 1024}MB，请拆分后重新导入',
    );
  }
  if (text.trim().isEmpty) throw const FormatException('文件为空');
  // A recognized archive is never retried as a lossy generic table.
  if (RegExp(r'^\s*"?课序备份版本"?[,\t;]').hasMatch(text)) {
    final backup = CsvBackup.decode(text);
    return SmartImportDocument(
      name: request.name,
      format: 'backup',
      backup: backup,
      firstMonday: backup.term?.firstMonday,
      totalWeeks: backup.term?.totalWeeks,
      periods: backup.periods,
      notes: ['已识别为课汐完整备份；使用完整备份校验与恢复流程'],
    );
  }
  if (RegExp(r'^\s*BEGIN:VCALENDAR', caseSensitive: false).hasMatch(text)) {
    return _parseIcs(request, text);
  }
  if (structured) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      throw const FormatException('工作簿数据损坏');
    }
    if (decoded is! Map || decoded['sheets'] is! List) {
      throw const FormatException('不是可识别的工作簿数据');
    }
    final sheets = decoded['sheets'] as List;
    if (sheets.isEmpty || sheets.length > 50) {
      throw const FormatException('工作簿为空或工作表超过50张');
    }
    if (request.sheetIndex < 0 || request.sheetIndex >= sheets.length) {
      throw const FormatException('所选工作表不存在');
    }
    final names = <String>[];
    var cells = 0;
    for (final sheet in sheets) {
      if (sheet is! Map || sheet['name'] is! String || sheet['rows'] is! List) {
        throw const FormatException('工作表结构无效');
      }
      names.add(sheet['name'] as String);
      final rows = sheet['rows'] as List;
      if (rows.length > 1000) throw const FormatException('单张工作表超过1000行');
      for (final row in rows) {
        if (row is! List ||
            row.length > 128 ||
            row.any((v) => v is! String || (v).length > 16384)) {
          throw const FormatException('工作表单元格无效或超过限制');
        }
        cells += row.length;
      }
    }
    if (cells > 64000) throw const FormatException('工作簿超过64000个单元格');
    final selected = sheets[request.sheetIndex] as Map;
    final records = <_TableRecord>[];
    final sourceRows = selected['rows'] as List;
    for (var i = 0; i < sourceRows.length; i++) {
      final values = List<String>.from(sourceRows[i] as List);
      if (values.any((v) => v.trim().isNotEmpty)) {
        records.add(_TableRecord(i + 1, values, jsonEncode(values)));
      }
    }
    final merges = List<String>.from(selected['merges'] as List? ?? []);
    if (merges.length > 2000) throw const FormatException('合并单元格超过2000处');
    return _parseTable(request, records, 'xlsx', names, merges);
  }
  if (RegExp(
        r'^\s*(?:<!doctype\s+html|<html|<table)',
        caseSensitive: false,
      ).hasMatch(text) ||
      text.startsWith('\u00d0\u00cf') ||
      request.name.toLowerCase().endsWith('.xls')) {
    throw const FormatException('暂不支持旧式XLS或HTML表格，请导出CSV或XLSX文件');
  }
  if (text.startsWith('PK\u0003\u0004')) {
    throw const FormatException('请通过系统文件选择器读取XLSX工作簿');
  }
  return _parseTable(
    request,
    _readTable(text),
    CsvImport.detectDelimiter(text) == '\t' ? 'tsv' : 'csv',
    const [],
    const [],
  );
}

String _errorMessage(Object error) => error.toString().replaceFirst(
  RegExp(r'^(FormatException|Invalid argument\(s\)|Bad state):\s*'),
  '',
);

// A content key establishes exact repeats only; it is not an update identity.
String _fingerprint(String value) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(value)) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}
