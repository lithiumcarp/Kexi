import 'package:flutter/material.dart';

import 'domain/calendar.dart';
import 'domain/models.dart';
import 'importing/import_document.dart';
import 'p2_popup.dart' show P2DropdownField;
import 'p2_visual.dart';
import 'p2_import_surface.dart';

const importFieldLabels = <String, String>{
  'name': '课程名称',
  'weekday': '星期',
  'periods': '节次范围',
  'startPeriod': '开始节次',
  'endPeriod': '结束节次',
  'weeks': '教学周',
  'startWeek': '开始周',
  'endWeek': '结束周',
  'parity': '单双周',
  'teacher': '教师',
  'room': '地点',
  'startTime': '开始时间',
  'timeRange': '起止时间（同一列）',
  'endTime': '结束时间',
  'date': '实际日期',
};

class P2ImportMappingPage extends StatefulWidget {
  const P2ImportMappingPage({super.key, required this.document});
  final SmartImportDocument document;
  @override
  State<P2ImportMappingPage> createState() => _MappingState();
}

class _MappingState extends State<P2ImportMappingPage> {
  late final Map<String, int> mapping = Map.of(widget.document.mapping);
  @override
  Widget build(BuildContext context) => P2BrandedScaffold(
    title: '调整识别',
    onBack: () => Navigator.maybePop(context),
    body: P2PageList(
      padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 36),
      children: [
        const P2PageIntro(
          eyebrow: 'IMPORT · 对应关系',
          title: '让每一列各就其位',
          description: '选择文件中对应的列。修改会重新识别所有课程；原文件保持不变。',
        ),
        const SizedBox(height: 18),
        P2ImportSection(
          child: Column(
            children: [
              for (final entry in importFieldLabels.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: P2DropdownField<int>(
                    key: ValueKey('mapping-${entry.key}-${mapping[entry.key]}'),
                    initialValue: mapping[entry.key] ?? -1,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: entry.value),
                    items: [
                      const DropdownMenuItem(
                        value: -1,
                        child: Text('文件未提供 / 不使用'),
                      ),
                      for (var i = 0; i < widget.document.headers.length; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text(
                            '${i + 1}. ${widget.document.headers[i]}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() {
                      if (value == null || value < 0) {
                        mapping[entry.key] = -1;
                      } else {
                        mapping[entry.key] = value;
                      }
                    }),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (widget.document.table.isNotEmpty)
          P2ImportSection(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '原始内容示例',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                for (final values in widget.document.table.take(3))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      values.join(' · '),
                      style: const TextStyle(fontSize: 12, height: 1.6),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: () => Navigator.pop(context, mapping),
          child: const Text('应用并重新识别'),
        ),
      ],
    ),
  );
}

class P2ImportRowEditor extends StatefulWidget {
  const P2ImportRowEditor({
    super.key,
    required this.row,
    required this.schedule,
  });
  final SmartImportRow row;
  final ScheduleSnapshot schedule;
  @override
  State<P2ImportRowEditor> createState() => _RowEditorState();
}

class _RowEditorState extends State<P2ImportRowEditor> {
  late final fields = <String, TextEditingController>{
    'name': TextEditingController(text: widget.row.course.name),
    'weekday': TextEditingController(text: widget.row.course.weekday),
    'periods': TextEditingController(text: widget.row.course.periods),
    'weeks': TextEditingController(text: widget.row.course.weeks),
    'teacher': TextEditingController(text: widget.row.course.teacher),
    'room': TextEditingController(text: widget.row.course.room),
    'startTime': TextEditingController(
      text: widget.row.startMinute == null
          ? ''
          : formatClock(widget.row.startMinute!),
    ),
    'endTime': TextEditingController(
      text: widget.row.endMinute == null
          ? ''
          : formatClock(widget.row.endMinute!),
    ),
    'date': TextEditingController(text: widget.row.date?.iso ?? ''),
  };
  late bool clock = widget.row.startMinute != null;
  late String? reuse = widget.row.course.reuseCourseId;
  String? error;
  bool sourceAcknowledged = false;
  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  void save() {
    try {
      if ((widget.row.issues.isNotEmpty ||
              widget.row.course.sourceError != null) &&
          !sourceAcknowledged) {
        setState(() => error = '原始内容存在未完整识别的信息，请核对并确认下方的导入范围，或返回后排除此行。');
        return;
      }
      final date = fields['date']!.text.trim().isEmpty
          ? null
          : CalendarDate.parse(fields['date']!.text.trim());
      final start = clock ? parseClock(fields['startTime']!.text.trim()) : null;
      final end = clock ? parseClock(fields['endTime']!.text.trim()) : null;
      if (clock) TimeRange(start!, end!);
      final original = widget.row.course;
      final row = widget.row.copyWith(
        course: original.copyWith(
          name: fields['name']!.text.trim(),
          weekday: fields['weekday']!.text.trim(),
          periods: clock ? '' : fields['periods']!.text.trim(),
          weeks: fields['weeks']!.text.trim(),
          teacher: fields['teacher']!.text.trim(),
          room: fields['room']!.text.trim(),
          reuseCourseId: reuse,
          clearReuseCourseId: reuse == null,
          clearSourceError: true,
        ),
        startMinute: start,
        endMinute: end,
        date: date,
        clearDate: date == null,
        clearStartMinute: !clock,
        clearEndMinute: !clock,
        issues: const [],
      );
      Navigator.pop(context, row);
    } catch (e) {
      setState(() => error = '请检查日期 YYYY-MM-DD、时间 HH:mm 和起止顺序。');
    }
  }

  @override
  Widget build(BuildContext context) {
    final same = widget.schedule.courses
        .where((c) => c.fullName.trim() == fields['name']!.text.trim())
        .toList();
    return P2BrandedScaffold(
      title: '修正导入内容',
      onBack: () => Navigator.maybePop(context),
      body: P2PageList(
        padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 36),
        children: [
          P2PageIntro(
            eyebrow: 'IMPORT · 核对',
            title: '修正导入内容',
            description: '文件第${widget.row.course.line}行。仅修改本次预览，不改写原文件。',
          ),
          const SizedBox(height: 18),
          P2ImportSection(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final key in [
                  'name',
                  'weekday',
                  'weeks',
                  'teacher',
                  'room',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: TextField(
                      key: Key('csv-row-$key'),
                      controller: fields[key],
                      decoration: InputDecoration(
                        labelText: importFieldLabels[key],
                      ),
                      onChanged: key == 'name'
                          ? (_) => setState(() => reuse = null)
                          : null,
                    ),
                  ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('使用具体起止时间'),
                  subtitle: const Text('关闭时按学校节次导入'),
                  value: clock,
                  onChanged: (v) => setState(() => clock = v),
                ),
                if (clock) ...[
                  TextField(
                    key: const Key('csv-row-startTime'),
                    controller: fields['startTime'],
                    decoration: const InputDecoration(
                      labelText: '开始时间 · HH:mm',
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    key: const Key('csv-row-endTime'),
                    controller: fields['endTime'],
                    decoration: const InputDecoration(
                      labelText: '结束时间 · HH:mm',
                    ),
                  ),
                ] else
                  TextField(
                    key: const Key('csv-row-periods'),
                    controller: fields['periods'],
                    decoration: const InputDecoration(
                      labelText: '节次 · 如1-2或早读',
                    ),
                  ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('csv-row-date'),
                  controller: fields['date'],
                  decoration: const InputDecoration(
                    labelText: '指定日期 · YYYY-MM-DD（选填）',
                    helperText: '有实际日期时保留该日期；否则按星期和教学周安排。',
                  ),
                ),
                if (same.length > 1) ...[
                  const SizedBox(height: 14),
                  P2DropdownField<String>(
                    initialValue: same.any((c) => c.id == reuse) ? reuse : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '选择要复用的同名课程'),
                    items: [
                      for (final c in same)
                        DropdownMenuItem(
                          value: c.id,
                          child: Text(
                            '${c.fullName} · ${c.teacher ?? '教师未填写'}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => reuse = v),
                  ),
                ],
                if (widget.row.issues.isNotEmpty ||
                    widget.row.course.sourceError != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    [
                      ...widget.row.issues,
                      if (widget.row.course.sourceError != null)
                        widget.row.course.sourceError!,
                    ].join('\n'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      height: 1.6,
                    ),
                  ),
                  CheckboxListTile(
                    key: const Key('import-source-ack'),
                    contentPadding: EdgeInsets.zero,
                    value: sourceAcknowledged,
                    onChanged: (v) =>
                        setState(() => sourceAcknowledged = v == true),
                    title: const Text('已核对原始内容，仅按本页填写的信息导入'),
                    subtitle: const Text(
                      '无法识别的重复规则或其他源信息不会自动补全。需要多条安排时，请分别补充。',
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(error!),
            ),
          if (widget.row.raw.isNotEmpty) ...[
            const SizedBox(height: 14),
            ExpansionTile(
              title: const Text('查看原始内容'),
              children: [
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    widget.row.raw,
                    style: const TextStyle(fontSize: 12, height: 1.6),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          FilledButton(
            key: const Key('csv-row-save'),
            onPressed: save,
            child: const Text('更新预览'),
          ),
        ],
      ),
    );
  }
}

class P2ImportWeekPreview extends StatelessWidget {
  const P2ImportWeekPreview({super.key, required this.events});
  final List<({String title, String subtitle, int weekday, int start})> events;
  @override
  Widget build(BuildContext context) => P2BrandedScaffold(
    title: '一周安排预览',
    onBack: () => Navigator.maybePop(context),
    body: ListView.builder(
      padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 36),
      itemCount: 7,
      itemBuilder: (context, i) {
        final day = events.where((e) => e.weekday == i + 1).toList()
          ..sort((a, b) => a.start.compareTo(b.start));
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: P2ImportSection(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '周${['一', '二', '三', '四', '五', '六', '日'][i]}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (day.isEmpty)
                  const Text('这一天没有安排', style: TextStyle(fontSize: 13)),
                for (final e in day)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          e.subtitle,
                          style: const TextStyle(fontSize: 12, height: 1.5),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
