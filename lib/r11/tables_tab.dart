import 'package:flutter/material.dart';

import '../domain/calendar.dart';
import '../domain/occurrence_resolver.dart';
import '../p2_my.dart' show MyOpenPage;
import '../p2_palette.dart';
import '../p2_smart_import.dart';
import '../p2_import_history.dart';
import '../p2_store.dart';
import '../p2_term_weeks.dart';
import '../p2_timetables.dart';
import '../p2_setup.dart' show showP2Error;
import '../p2_visual.dart';
import 'day_editor.dart';
import 'r11_tokens.dart';
import 'r11_widgets.dart';
import 'subjects_page.dart';

/// R10 tab 3 "课表集": the active timetable, other saved timetables and quick
/// management. Every control calls a real store/route; nothing is simulated.
class R11TablesContent extends StatelessWidget {
  const R11TablesContent({
    super.key,
    required this.store,
    required this.openPage,
    required this.now,
    required this.onOpenWeek,
  });
  final P2Store store;
  final MyOpenPage openPage;
  final DateTime Function() now;
  final VoidCallback onOpenWeek;

  @override
  Widget build(BuildContext context) {
    final schedule = store.snapshot!;
    final palette = P2Palette.of(context);
    final term = schedule.term!;
    final t = now();
    final today = CalendarDate(t.year, t.month, t.day);
    final week = term.weekOf(today);
    final resolver = OccurrenceResolver(schedule);
    final shownWeek = (week ?? 1).clamp(1, term.totalWeeks);
    // Two rows of seven: this teaching week and the next (density only).
    List<int> counts(int w) {
      if (w > term.totalWeeks) return List.filled(7, 0);
      final items = resolver.forTeachingWeek(w);
      return [
        for (var d = 1; d <= 7; d++)
          items.where((o) => o.actualDate.weekday == d).length,
      ];
    }

    final rows = [counts(shownWeek), counts(shownWeek + 1)];
    final others = store.timetables
        .where((table) => table.id != store.activeTimetableId)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const P2PageIntro(
          eyebrow: 'YOUR SCHEDULES',
          title: '课表集',
          primary: true,
        ),
        const R11SectionTitle('正在使用'),
        DecoratedBox(
          key: const Key('r11-active-table'),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(R11Tokens.radiusHero),
            border: Border.all(color: palette.line, width: .8),
          ),
          child: Padding(
            padding: const EdgeInsets.all(R11Tokens.cardPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: palette.navSelected.withValues(alpha: .10),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        week == null ? '学期之外' : '当前学期',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.navSelected,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.check_circle_outline_rounded,
                      color: palette.muted,
                      size: 22,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  store.activeTimetableName,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${week == null ? '学期之外' : '第 $week / ${term.totalWeeks} 周'} · ${schedule.courses.length} 门科目 · 首周 ${term.firstMonday.month}月${term.firstMonday.day}日',
                  style: TextStyle(fontSize: 13, color: palette.muted),
                ),
                const SizedBox(height: 14),
                Semantics(
                  label: '本周与下周每日课程密度',
                  child: Column(
                    children: [
                      for (final row in rows)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Row(
                            children: [
                              for (final c in row)
                                Expanded(
                                  child: Container(
                                    height: 26,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 2.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: c == 0
                                          ? palette.inset
                                          : Color.lerp(
                                              palette.inset,
                                              const Color(0xFF6275AF),
                                              (.25 + c * .12).clamp(0, .6),
                                            ),
                                      borderRadius: BorderRadius.circular(7),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    R11Pill(
                      key: const Key('r11-open-week'),
                      label: '打开课表',
                      primary: true,
                      onPressed: onOpenWeek,
                    ),
                    R11Pill(
                      key: const Key('r11-manage-terms'),
                      label: '管理课表',
                      icon: Icons.tune_rounded,
                      onPressed: store.saving
                          ? null
                          : () => openPage(P2TimetablesPage(store: store)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        R11SectionTitle(
          '其他课表',
          action: '新建课表',
          onAction: store.saving
              ? null
              : () => openPage(P2TimetablesPage(store: store)),
        ),
        if (others.isEmpty)
          R11Group(
            children: [
              R11Row(
                icon: Icons.layers_outlined,
                title: '暂无其他课表',
                subtitle: '新建或复制课表后会显示在这里，可一键切换',
                onTap: store.saving
                    ? null
                    : () => openPage(P2TimetablesPage(store: store)),
              ),
            ],
          )
        else
          R11Group(
            children: [
              for (final table in others)
                R11Row(
                  key: Key('r11-switch-${table.id}'),
                  icon: Icons.layers_outlined,
                  title: table.name,
                  subtitle: '点按切换为当前课表',
                  onTap: store.saving
                      ? null
                      : () async {
                          try {
                            await store.switchTimetable(table.id);
                          } catch (error) {
                            if (context.mounted) showP2Error(context, error);
                          }
                        },
                ),
            ],
          ),
        const R11SectionTitle('快捷管理'),
        R11Group(
          children: [
            R11Row(
              key: const Key('r11-open-editor'),
              icon: Icons.edit_calendar_outlined,
              title: '排课编辑',
              subtitle: '单日时间轴拖动、拉伸、跨日移动，支持撤销重做',
              onTap: () => openPage(R11DayEditorPage(store: store, now: now)),
            ),
            R11Row(
              key: const Key('r11-subjects'),
              icon: Icons.category_outlined,
              title: '科目库',
              subtitle: '名称、颜色、图标与默认教师教室',
              onTap: () => openPage(R11SubjectsPage(store: store)),
            ),
            R11Row(
              icon: Icons.file_upload_outlined,
              title: '导入课表',
              subtitle: 'CSV、表格、ICS，先预览再确认写入',
              onTap: () => openPage(P2CsvImportPage(store: store)),
            ),
            R11Row(
              icon: Icons.history_rounded,
              title: '导入历史',
              subtitle: '查看与撤销最近的导入',
              onTap: () => openPage(P2ImportHistoryPage(store: store)),
            ),
            R11Row(
              icon: Icons.date_range_outlined,
              title: '学期与教学周',
              subtitle: '开学日期、总周数',
              onTap: () => openPage(P2TermWeeksPage(store: store)),
            ),
            R11Row(
              icon: Icons.content_copy_rounded,
              title: '复制当前课表',
              subtitle: '延续课程、老师、颜色设置',
              onTap: store.saving
                  ? null
                  : () => openPage(P2TimetablesPage(store: store)),
            ),
          ],
        ),
      ],
    );
  }
}
