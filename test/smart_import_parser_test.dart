import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/csv_import.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/csv_backup.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/importing/import_document.dart';

SmartImportDocument parse(
  String text, {
  String name = 'test.csv',
  Map<String, int> mapping = const {},
  int sheetIndex = 0,
}) => parseSmartImport(
  SmartImportRequest(
    name: name,
    text: text,
    mapping: mapping,
    sheetIndex: sheetIndex,
  ),
);
String ics(String events) =>
    'BEGIN:VCALENDAR\r\nVERSION:2.0\r\n$events\r\nEND:VCALENDAR';
String event(String fields) => 'BEGIN:VEVENT\r\n$fields\r\nEND:VEVENT';

void main() {
  test('recognized headers win over separators inside week lists', () {
    final doc = parse(
      '教务导出\n课程全称,上课星期,起止时间,周次,上课教室\n'
      '大学英语,周１,０８：３０—０９：１０,1-3;5-7;9-11,Ａ楼\n'
      '经济学,星期三,10:15 至 11:45,2-4;6-8;10-12,\n'
      '课程全称,上课星期,起止时间,周次,上课教室\n'
      '实验课,周五,13:30~14:15,1;3;5\n',
    );
    expect(doc.rows.map((r) => r.course.name), ['大学英语', '经济学', '实验课']);
    expect(doc.rows.map((r) => r.course.line), [3, 4, 6]);
    expect(doc.rows.first.course.room, 'Ａ楼');
    expect(doc.rows.first.course.weekday, '1');
    expect(doc.rows.map((r) => (r.startMinute, r.endMinute)), [
      (510, 550),
      (615, 705),
      (810, 855),
    ]);
    expect(doc.rows.every((r) => r.issues.isEmpty), isTrue);
    expect(doc.notes.join(' '), contains('重复表头'));
  });

  test('clock ranges infer only complete, unambiguous times', () {
    final doc = parse(
      '课程名称,星期,上课时间,下课时间,起止时间,周次\n'
      '正确,周一,8:30–9:10,,,1\n'
      '冲突,周二,08:30,09:10,08:45–09:15,1\n'
      '倒序,周三,,,10:30 至 10:00,1\n',
    );
    expect(doc.rows.first.issues, isEmpty);
    expect(doc.rows.first.startMinute, 510);
    for (final row in doc.rows.skip(1)) {
      expect(row.issues, isNotEmpty);
      expect((row.startMinute, row.endMinute), (null, null));
    }
  });

  test(
    'unmapped course name cannot turn course rows into school-time metadata',
    () {
      final doc = parse(
        '自定义名称,星期,节次,开始时间,结束时间,周次\n'
        '拓扑学,周三,1,08:30,09:10,1-12\n',
        mapping: {'name': 0},
      );
      expect(doc.periods, isEmpty);
      expect(doc.rows.single.course.name, '拓扑学');
      expect(doc.rows.single.issues, isEmpty);
    },
  );

  test(
    'mixed weeks keep holes and scoped parity instead of widening ranges',
    () {
      expect(CsvImport.weeks('4、7-11', 20).weeksThrough(20), [
        4,
        7,
        8,
        9,
        10,
        11,
      ]);
      expect(CsvImport.weeks('1-7单周;8-12双周', 20).weeksThrough(20), [
        1,
        3,
        5,
        7,
        8,
        10,
        12,
      ]);
      expect(() => CsvImport.weeks('1-7、8-12单周', 20), throwsFormatException);
      expect(() => CsvImport.weeks('1-7单双周', 20), throwsFormatException);
    },
  );

  test('legacy reader accepts actual split period and week count headers', () {
    final rows = CsvImport.read(
      File('test/fixtures/smart_import_sample.csv').readAsStringSync(),
    );
    expect(rows.length, 23);
    expect(rows.map((r) => r.name).toSet().length, 9);
    expect(rows[12].periods, '5');
    expect(rows.first.periods, '1-2');
    expect(rows.first.weeks, '4、7-11');
  });

  test('legacy reader detects TSV and explanatory lines', () {
    final rows = CsvImport.read(
      '教务导出\n课程名称\t星期\t课时\t周数\n"课程,甲"\tMonday\t1\t1-8\n',
    );
    expect(rows.single.name, '课程,甲');
    expect(rows.single.line, 3);
    expect(CsvImport.weekday(rows.single.weekday), 1);
  });

  test('smart sample retains 23 distinct arrangements without inventing a calendar or clocks', () {
    final doc = parse(
      File('test/fixtures/smart_import_sample.csv').readAsStringSync(),
    );
    expect(doc.rows.length, 23);
    expect(doc.rows.map((r) => r.course.name).toSet().length, 9);
    expect(doc.rows.first.course.weeks, '4、7-11');
    expect(doc.rows[12].course.periods, '5');
    expect(doc.firstMonday, isNull);
    expect(doc.totalWeeks, isNull);
    expect(doc.periods, isEmpty);
    expect(
      doc.rows.every((r) => r.startMinute == null && r.date == null),
      isTrue,
    );
    expect(doc.table.length, 23);
    expect(doc.headers.length, 7);
    expect(doc.rows.first.raw, contains('经济数学1'));
  });

  test('mapping reparses unknown headers while retaining invalid and incomplete rows', () {
    final text = '甲,乙,丙,丁\n数学,Mon,1,4、7-11\n坏行,0,,\n';
    final unknown = parse(text);
    expect(unknown.rows.length, 3);
    expect(unknown.rows.first.issues, isNotEmpty);
    final mapped = parse(
      text,
      mapping: {'name': 0, 'weekday': 1, 'periods': 2, 'weeks': 3},
    );
    // Unknown header-like labels stay visible until explicitly excluded.
    expect(mapped.rows.first.course.name, '甲');
    expect(mapped.rows.first.issues, isNotEmpty);
    expect(mapped.rows[1].course.name, '数学');
    expect(mapped.rows[1].course.weekday, '1');
    expect(mapped.rows[1].issues, isEmpty);
    expect(mapped.rows.last.issues.length, greaterThanOrEqualTo(3));
    expect(mapped.rows.last.course.included, isTrue);
    expect(mapped.rows.last.course.weeks, isEmpty);
    expect(
      SmartImportRow.fromJson(jsonDecode(jsonEncode(mapped.rows.last.toJson())))
          .raw,
      mapped.rows.last.raw,
    );
    expect(
      SmartImportRequest.fromJson(
        SmartImportRequest(
          name: 'a',
          text: text,
          mapping: {'name': 0},
        ).toJson(),
      ).mapping,
      {'name': 0},
    );
  });

  test('clock table keeps 40 minute times dates and unambiguous source ids', () {
    final a = parse(
      'UID;Course;Date;Start Time;End Time;Teacher;Location\nid-1;实验;2026-10-20;11:55;12:35;张老师;A203\n',
    );
    expect(a.rows.single.startMinute, 715);
    expect(a.rows.single.endMinute, 755);
    expect(a.rows.single.date, CalendarDate(2026, 10, 20));
    expect(a.rows.single.course.weeks, isEmpty);
    expect(a.rows.single.issues, isEmpty);
    final b = parse(
      'UID,Course,Date,Start Time,End Time\nid-1,实验新版,2026-10-20,11:55,12:35\n',
    );
    expect(a.rows.single.sourceKey, b.rows.single.sourceKey);
    final seconds = parse(
      'Course,Date,Start Time,End Time\n实验,2026-10-20,11:55:30,12:35:00\n',
    );
    expect(seconds.rows.single.issues, isNotEmpty);
    expect(seconds.rows.single.startMinute, isNull);
  });

  test(
    'metadata and companion clock list are read without inventing periods',
    () {
      final doc = parse(
        '首周日期,2026-10-05\n总教学周数,20\n节次,开始时间,结束时间\n1,08:00,08:40\n2,08:50,09:35\n课程名称,星期,开始节数,结束节数,周数\n实验,周二,1,2,1-16\n',
      );
      expect(doc.firstMonday, CalendarDate(2026, 10, 5));
      expect(doc.totalWeeks, 20);
      expect(doc.periods.map((p) => p.endMinute - p.startMinute), [40, 45]);
      expect(doc.rows.length, 1);
      final only = parse('节次,开始时间,结束时间\n1,08:00,08:40\n');
      expect(only.rows, isEmpty);
      expect(only.periods.single.endMinute, 520);
    },
  );

  test(
    'grid keeps multiple courses, embedded metadata and missing week issues',
    () {
      final doc = parse(
        '节次,周一,周二\n1-2,"数学\n教师:张老师\n地点:A203\n1-8周\n\n英语\n9-16周",阅读\n',
      );
      expect(doc.rows.map((r) => r.course.name), ['数学', '英语', '阅读']);
      expect(doc.rows.first.course.teacher, '张老师');
      expect(doc.rows.first.course.room, 'A203');
      expect(doc.rows.first.course.weeks, '1-8周');
      expect(doc.rows.last.course.weeks, isEmpty);
      expect(doc.rows.last.issues, isNotEmpty);
    },
  );

  test(
    'XLSX sheet selection and vertical grid merge preserve one source meeting',
    () {
      final text = jsonEncode({
        'sheets': [
          {
            'name': '说明',
            'rows': [
              ['请选课表'],
            ],
          },
          {
            'name': '课表',
            'rows': [
              ['节次', '周一', '周二'],
              ['1', '数学\n1-8周', ''],
              ['2', '', ''],
            ],
            'merges': ['B2:B3'],
          },
        ],
      });
      final doc = parse(text, name: '课表.xlsx', sheetIndex: 1);
      expect(doc.sheetNames, ['说明', '课表']);
      expect(doc.rows.length, 1);
      expect(doc.rows.single.course.periods, '1-2');
      expect(
        () => parse(text, name: 'x.xlsx', sheetIndex: 9),
        throwsFormatException,
      );
    },
  );

  test('unreliable XLSX formulas and horizontal merges require review', () {
    final doc = parse(
      jsonEncode({
        'sheets': [
          {
            'name': '课表',
            'rows': [
              ['节次', '周一', '周二'],
              ['1', '【公式没有静态值，请另存为数值】', ''],
            ],
            'merges': ['B2:C2'],
          },
        ],
      }),
      name: 't.xlsx',
    );
    expect(doc.rows.length, 1);
    expect(doc.rows.single.issues, isNotEmpty);
    expect(doc.rows.single.raw, contains('公式'));
  });

  test('backup signature restores verified archive and corruption never falls back', () {
    final archive = CsvBackup.encode(
      ScheduleSnapshot(
        term: TeachingTerm(
          id: 't',
          firstMonday: CalendarDate(2026, 10, 5),
          totalWeeks: 20,
        ),
      ),
    );
    final doc = parse(archive);
    expect(doc.backup!.term!.totalWeeks, 20);
    expect(doc.format, 'backup');
    expect(
      () => parse(archive.replaceFirst('2026-10-05', '2026-10-06')),
      throwsFormatException,
    );
    expect(() => parse('课序备份版本,记录类型\n9,校历'), throwsFormatException);
  });

  test('ICS expands bounded weekly times with EXDATE RDATE and moved occurrence identity', () {
    final doc = parse(
      ics(
        '${event('UID:math\r\nSUMMARY:数学\r\nDTSTART;TZID=Asia/Shanghai:20261005T080000\r\nDTEND;TZID=Asia/Shanghai:20261005T084000\r\nRRULE:FREQ=WEEKLY;COUNT=4\r\nEXDATE;TZID=Asia/Shanghai:20261012T080000\r\nRDATE;TZID=Asia/Shanghai:20261028T080000')}\r\n${event('UID:math\r\nRECURRENCE-ID;TZID=Asia/Shanghai:20261019T080000\r\nSUMMARY:数学\r\nDTSTART;TZID=Asia/Shanghai:20261020T090000\r\nDURATION:PT40M')}',
      ),
      name: 't.ics',
    );
    expect(doc.rows.map((r) => r.date!.iso), [
      '2026-10-05',
      '2026-10-20',
      '2026-10-26',
      '2026-10-28',
    ]);
    expect(doc.rows[1].startMinute, 540);
    expect(doc.rows[1].endMinute, 580);
    expect(doc.rows[1].sourceKey, contains('20261019T080000'));
    expect(doc.firstMonday, isNull);
    expect(doc.rows.every((r) => r.issues.isEmpty), isTrue);
  });

  test('ICS UTC rolls into school date and local floating time remains explicit', () {
    final doc = parse(
      ics(
        '${event('UID:a\r\nSUMMARY:晚课\r\nDTSTART:20261005T230000Z\r\nDURATION:PT40M')}\r\n${event('UID:b\r\nSUMMARY:早课\r\nDTSTART:20261006T080000\r\nDURATION:PT45M')}',
      ),
    );
    expect(doc.rows.first.date!.iso, '2026-10-06');
    expect(doc.rows.first.startMinute, 420);
    expect(doc.rows.last.startMinute, 480);
    expect(doc.notes.join(' '), contains('本地'));
  });

  test('ICS unsupported data stays visible and does not silently truncate', () {
    for (final fields in [
      'DTSTART;VALUE=DATE:20261005',
      'DTSTART;TZID=America/New_York:20261005T080000\r\nDURATION:PT45M',
      'DTSTART:20261005T080030\r\nDURATION:PT45M',
      'DTSTART:20261005T230000\r\nDURATION:PT2H',
      'DTSTART:20261005T080000\r\nDURATION:PT45M\r\nRRULE:FREQ=WEEKLY',
      'DTSTART:20261005T080000\r\nDURATION:PT45M\r\nRRULE:FREQ=MONTHLY;COUNT=2',
    ]) {
      final doc = parse(ics(event('UID:x\r\nSUMMARY:待核对\r\n$fields')));
      expect(doc.rows, isNotEmpty, reason: fields);
      expect(doc.rows.any((r) => r.issues.isNotEmpty), isTrue, reason: fields);
    }
    expect(
      () => parse(
        ics(
          event(
            'SUMMARY:超限\r\nDTSTART:20261005T080000\r\nDURATION:PT45M\r\nRRULE:FREQ=WEEKLY;COUNT=501',
          ),
        ),
      ),
      throwsFormatException,
    );
  });

  test('ICS BYDAY interval and UNTIL preserve exact dates without teaching week inference', () {
    final doc = parse(
      ics(
        event(
          'UID:biweekly\r\nSUMMARY:研讨\r\nDTSTART:20261006T080000\r\nDURATION:PT45M\r\nRRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,TH;UNTIL=20261022T080000',
        ),
      ),
    );
    expect(doc.rows.map((r) => r.date!.iso), [
      '2026-10-06',
      '2026-10-08',
      '2026-10-20',
      '2026-10-22',
    ]);
  });

  test('oversize malformed tables and source row overflow fail explicitly', () {
    expect(() => parse('课程名称,星期,课时,教学周\n"坏行'), throwsFormatException);
    expect(
      () => parse('课程名称,星期,课时,教学周\n${List.filled(501, '数学,1,1,1-8\n').join()}'),
      throwsFormatException,
    );
    expect(
      () => parse(List.filled(2 * 1024 * 1024 + 1, 'a').join()),
      throwsFormatException,
    );
  });

  test('headerless rows are all retained for column mapping', () {
    final doc = parse('数学,周一,1,1-8\n英语,周二,2,2-10\n');
    expect(doc.rows.length, 2);
    expect(doc.table.first.first, '数学');
    expect(doc.rows.first.raw, contains('数学'));
    expect(doc.rows.first.issues, isNotEmpty);
    final mapped = parse(
      '数学,周一,1,1-8\n英语,周二,2,2-10\n',
      mapping: {'name': 0, 'weekday': 1, 'periods': 2, 'weeks': 3},
    );
    expect(mapped.rows.first.course.name, '数学');
  });

  test('contradictory explicit weekday and date require review', () {
    final doc = parse('课程名称,星期,日期,开始时间,结束时间\n实验,周一,2026-10-20,08:00,08:40\n');
    expect(doc.rows.single.issues, isNotEmpty);
    expect(doc.rows.single.date, CalendarDate(2026, 10, 20));
  });

  test(
    'grid recognizes conventional compact multi course fragments safely',
    () {
      final doc = parse(
        '节次,周一,周二\n1-2,"数学\n张老师\nA203\n1-8周(1-2节)\n英语\n李老师\nB204\n9-16周(1-2节)",\n',
      );
      expect(doc.rows.length, 2);
      expect(doc.rows.first.course.name, '数学');
      expect(doc.rows.first.course.teacher, '张老师');
      expect(doc.rows.first.course.room, 'A203');
      expect(doc.rows.first.course.weeks, '1-8周');
      expect(doc.rows.first.course.periods, '1-2节');
    },
  );

  test(
    'duplicate UID table rows require review and cannot hide as one source',
    () {
      final doc = parse(
        'UID,课程名称,星期,节次,教学周\nsame,数学,1,1,1-8\nsame,英语,2,2,1-8\n',
      );
      expect(doc.rows.length, 2);
      expect(doc.rows.every((r) => r.issues.isNotEmpty), isTrue);
    },
  );

  test('conflicting calendar metadata does not retain one arbitrary value', () {
    final doc = parse(
      '首周日期,2026-10-05\n首周日期,2026-10-12\n总周数,20\n总周数,18\n课程名称,星期,课时,教学周\n数学,1,1,1-8\n',
    );
    expect(doc.firstMonday, isNull);
    expect(doc.totalWeeks, isNull);
    expect(doc.notes, isNotEmpty);
  });

  test('ICS raw source includes folded property continuation and unsupported source unchanged', () {
    final doc = parse(
      ics(
        event(
          'UID:fold\r\nSUMMARY:很长的\r\n 课程名称\r\nDTSTART:20261005T080000\r\nDURATION:PT40M',
        ),
      ),
    );
    expect(doc.rows.single.course.name, '很长的课程名称');
    expect(doc.rows.single.raw, contains('SUMMARY:很长的\r\n 课程名称'));
    final json = SmartImportDocument.fromJson(
      jsonDecode(jsonEncode(doc.toJson())),
    );
    expect(json.rows.single.date, CalendarDate(2026, 10, 5));
    expect(json.rows.single.startMinute, 480);
  });

  test('ICS cancellation exception excludes exactly its original occurrence', () {
    final doc = parse(
      ics(
        '${event('UID:c\r\nSUMMARY:数学\r\nDTSTART:20261005T080000\r\nDURATION:PT40M\r\nRRULE:FREQ=WEEKLY;COUNT=3')}\r\n${event('UID:c\r\nRECURRENCE-ID:20261012T080000\r\nSTATUS:CANCELLED')}',
      ),
    );
    expect(doc.rows.map((r) => r.date!.iso), ['2026-10-05', '2026-10-19']);
  });

  test('merged subordinate data and numeric parity conventions are never silently assumed', () {
    final doc = parse(
      jsonEncode({
        'sheets': [
          {
            'name': '课表',
            'rows': [
              ['节次', '周一', '周二'],
              ['1', '数学\n1-8周', ''],
              ['2', '英语\n1-8周', ''],
            ],
            'merges': ['B2:B3'],
          },
        ],
      }),
      name: 't.xlsx',
    );
    expect(doc.rows.length, 2);
    expect(doc.rows.last.issues, isNotEmpty);
    final numeric = parse('课程名称,星期,节次,教学周,单双周\n数学,1,1,1-8,0\n');
    expect(numeric.rows.single.issues, isNotEmpty);
  });

  test('invalid companion timing rows fail explicitly rather than returning a partial schedule', () {
    expect(
      () => parse('节次,开始时间,结束时间\n1,08:00,08:40\n2,08:50:30,09:35\n'),
      throwsFormatException,
    );
  });

  test('week list commas cannot override a consistent tab or semicolon table delimiter', () {
    const weeks = '1,3,5,7,9,11,13,15,17,19';
    for (final separator in ['\t', ';']) {
      final text = [
        '课程名称$separator星期$separator课时$separator教学周',
        '数学$separator周一${separator}1$separator$weeks',
        '英语$separator周二${separator}2$separator$weeks',
      ].join('\n');
      expect(CsvImport.read(text).first.weeks, weeks);
      expect(parse(text).rows.first.course.weeks, weeks);
    }
  });

  test('ICS raw source preserves LF line endings exactly', () {
    const raw =
        'BEGIN:VEVENT\nUID:lf\nSUMMARY:数学\nDTSTART:20261005T080000\nDURATION:PT40M\nEND:VEVENT';
    expect(parse('BEGIN:VCALENDAR\n$raw\nEND:VCALENDAR').rows.single.raw, raw);
  });

  test('structured XLSX JSON uses a bounded expanded limit separate from plain CSV', () {
    final rows = <List<String>>[
      ['课程名称', '星期', '节次', '教学周', '教师'],
    ];
    final teacher = List.filled(7000, 'a').join();
    for (var i = 0; i < 350; i++) {
      rows.add(['数学$i', '1', '1', '1-8', teacher]);
    }
    final json = jsonEncode({
      'sheets': [
        {'name': '课表', 'rows': rows},
      ],
    });
    expect(utf8.encode(json).length, greaterThan(2 * 1024 * 1024));
    expect(parse(json, name: 'test.xlsx').rows.length, 350);
    expect(
      () => parse(List.filled(2 * 1024 * 1024 + 1, 'a').join()),
      throwsFormatException,
    );
    expect(
      () => parse('{${List.filled(8 * 1024 * 1024, 'a').join()}'),
      throwsFormatException,
    );
  });

  test('headerless date-only tables preserve the first course before and after mapping', () {
    const text = '数学,2026-10-20,08:00,09:00\n英语,2026-10-21,08:00,09:00';
    final unmapped = parse(text);
    expect(unmapped.rows.length, 2);
    expect(unmapped.table.first.first, '数学');
    final mapped = parse(
      text,
      mapping: {'name': 0, 'date': 1, 'startTime': 2, 'endTime': 3},
    );
    expect(mapped.rows.map((r) => r.course.name), ['数学', '英语']);
    expect(mapped.rows.map((r) => r.date!.iso), ['2026-10-20', '2026-10-21']);
    expect(
      mapped.rows.every(
        (r) => r.startMinute == 480 && r.endMinute == 540 && r.issues.isEmpty,
      ),
      isTrue,
    );
  });
}
