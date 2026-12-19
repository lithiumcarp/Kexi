import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/importing/import_document.dart';

void main() {
  test('rectangular XLSX metadata ignores only empty padding without losing dates or total weeks', () {
    final text = jsonEncode({
      'sheets': [
        {
          'name': '课程',
          'rows': [
            ['首周日期', '2026-09-28', '', '', '', '', ''],
            ['总教学周数', '20', '', '', '', '', ''],
            ['课程名称', '星期', '开始时间', '结束时间', '周数', '老师', '地点'],
            ['演示数学', '周一', '08:30', '10:00', '1-16', '演示教师', 'A101'],
          ],
        },
      ],
    });
    final document = parseSmartImport(
      SmartImportRequest(name: 'full.xlsx', text: text),
    );
    expect(document.firstMonday, CalendarDate(2026, 9, 28));
    expect(document.totalWeeks, 20);
    expect(document.rows, hasLength(1));
    expect(document.rows.single.startMinute, 510);
    expect(document.rows.single.endMinute, 600);
  });
}
