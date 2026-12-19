part of 'p2_smart_import.dart';

extension _ReviewForms on _SmartImportState {
  Widget calendarForm() => KeyedSubtree(
    key: calendarKey,
    child: P2ImportSection(
      key: const Key('import-calendar'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          P2ImportSectionTitle(
            number: '02',
            title: '校历安排',
            status: term == null ? '待补充' : '可核对',
            warning: term == null,
          ),
          const SizedBox(height: 6),
          Text(
            calendarSource,
            style: TextStyle(fontSize: 12, color: P2Palette.of(context).muted),
          ),
          const SizedBox(height: 14),
          P2DateField(
            label: '第一教学周的周一',
            value: monday,
            onlyMondays: true,
            onChanged: (v) => changed(() {
              monday = v;
              calendarSource = '用户确认';
            }),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('import-total-weeks'),
            controller: weeks,
            focusNode: weeksFocus,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: '总教学周数 · 1–60',
              helperText: '按学校校历确认；课程最大周次不等于学期总周数。',
              errorText:
                  weeks.text.isNotEmpty &&
                      ((int.tryParse(weeks.text) ?? 0) < 1 ||
                          (int.tryParse(weeks.text) ?? 0) > 60)
                  ? '请填写1–60之间的教学周数'
                  : null,
            ),
            onChanged: (_) => changed(() => calendarSource = '用户确认'),
          ),
        ],
      ),
    ),
  );
  Widget timesForm() => KeyedSubtree(
    key: timesKey,
    child: P2ImportSection(
      key: const Key('import-school-times'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          P2ImportSectionTitle(
            number: '03',
            title: '作息安排',
            status: timesMissing ? '待补充' : '可核对',
            warning: timesMissing,
          ),
          const SizedBox(height: 8),
          Text(
            periods.isEmpty
                ? '文件提供了节次，尚缺对应钟点。'
                : '$timesSource · ${periods.length}个时段',
            style: const TextStyle(fontSize: 12, height: 1.6),
          ),
          if (periods.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('核对起止时间'),
              children: [
                for (final period in periods)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(period.label),
                    trailing: Text(
                      '${formatClock(period.startMinute)}–${formatClock(period.endMinute)}',
                    ),
                  ),
              ],
            ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: busy ? null : editTimes,
                icon: const Icon(Icons.schedule_rounded, size: 18),
                label: Text(periods.isEmpty ? '建立作息' : '修改作息'),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : () => pick(times: true),
                icon: const Icon(Icons.upload_file_rounded, size: 18),
                label: const Text('导入配套作息表'),
              ),
            ],
          ),
          if (widget.store.timetables.isNotEmpty) ...[
            const SizedBox(height: 12),
            P2DropdownField<String>(
              initialValue: null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '沿用其他本地课表的作息'),
              items: [
                for (final table in widget.store.timetables)
                  DropdownMenuItem(value: table.id, child: Text(table.name)),
              ],
              onChanged: busy
                  ? null
                  : (id) {
                      if (id != null) reuseFromTimetable(id);
                    },
            ),
          ],
          for (final entry in recipes.entries.where(
            (e) => e.key.startsWith('times:'),
          ))
            TextButton(
              onPressed: busy ? null : () => reuseTimes(entry.key),
              child: Text('沿用「${entry.value['name'] ?? '已保存'}」作息'),
            ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('学校公开作息参考'),
            subtitle: const Text('标明资料年份，需核对当前校区与学期'),
            children: [
              for (final preset in schoolTimePresets)
                ListTile(
                  title: Text(preset.school),
                  subtitle: Text(preset.scope),
                  onTap: busy ? null : () => chooseSchoolPreset(preset),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
