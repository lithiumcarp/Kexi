import '../p2_live_bottom_sheet.dart';
import 'package:flutter/material.dart';

import '../domain/calendar.dart';
import '../local_preferences.dart';
import '../p2_palette.dart';
import '../p2_setup.dart' show showP2Error;
import '../p2_store.dart';
import '../p2_visual.dart';
import 'r11_tokens.dart';
import 'r11_widgets.dart';

/// One official holiday range (国务院办公厅通知).
class R12HolidayPreset {
  const R12HolidayPreset(this.name, this.startIso, this.endIso);
  final String name, startIso, endIso;
}

class R12HolidayYear {
  const R12HolidayYear(this.year, this.source, this.off, this.makeup);
  final int year;
  final String source;
  final List<R12HolidayPreset> off;
  final List<String> makeup;
}

/// Official arrangements, checked against gov.cn originals
/// (国办发明电〔2025〕7号 / 〔2026〕10号). Make-up days deliberately carry no
/// "follow" date: which weekday a school runs on a 调休 day is the school's
/// call, so the user picks it.
const r12HolidayYears = <R12HolidayYear>[
  R12HolidayYear(
    2026,
    '国办发明电〔2025〕7号',
    [
      R12HolidayPreset('元旦', '2026-01-01', '2026-01-03'),
      R12HolidayPreset('春节', '2026-02-15', '2026-02-23'),
      R12HolidayPreset('清明节', '2026-04-04', '2026-04-06'),
      R12HolidayPreset('劳动节', '2026-05-01', '2026-05-05'),
      R12HolidayPreset('端午节', '2026-06-19', '2026-06-21'),
      R12HolidayPreset('中秋节', '2026-09-25', '2026-09-27'),
      R12HolidayPreset('国庆节', '2026-10-01', '2026-10-07'),
    ],
    [
      '2026-01-04',
      '2026-02-14',
      '2026-02-28',
      '2026-05-09',
      '2026-09-20',
      '2026-10-10',
    ],
  ),
  R12HolidayYear(
    2027,
    '国办发明电〔2026〕10号',
    [
      R12HolidayPreset('元旦', '2027-01-01', '2027-01-03'),
      R12HolidayPreset('春节', '2027-02-05', '2027-02-13'),
      R12HolidayPreset('清明节', '2027-04-03', '2027-04-05'),
      R12HolidayPreset('劳动节', '2027-05-01', '2027-05-05'),
      R12HolidayPreset('端午节', '2027-06-09', '2027-06-09'),
      R12HolidayPreset('中秋节', '2027-09-15', '2027-09-15'),
      R12HolidayPreset('国庆节', '2027-10-01', '2027-10-07'),
    ],
    ['2027-01-31', '2027-02-14', '2027-05-08', '2027-09-26', '2027-10-09'],
  ),
];

const _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

String r12DateLabel(CalendarDate d) =>
    '${d.month}月${d.day}日 ${_weekdays[d.weekday - 1]}';

/// Weekday (Mon–Fri) dates of the official holiday nearest to [makeup]; the
/// likely "上哪天的课" answers. Pure, for tests.
List<CalendarDate> r12MakeupCandidates(CalendarDate makeup) {
  R12HolidayPreset? best;
  var bestGap = 1 << 30;
  for (final y in r12HolidayYears) {
    for (final h in y.off) {
      final s = CalendarDate.parse(h.startIso),
          e = CalendarDate.parse(h.endIso);
      final gap = makeup.compareTo(s) < 0
          ? s.daysSince(makeup)
          : makeup.daysSince(e);
      if (gap.abs() < bestGap) {
        bestGap = gap.abs();
        best = h;
      }
    }
  }
  if (best == null) return const [];
  final out = <CalendarDate>[];
  for (
    var d = CalendarDate.parse(best.startIso);
    d.compareTo(CalendarDate.parse(best.endIso)) <= 0;
    d = d.addDays(1)
  ) {
    if (d.weekday <= 5) out.add(d);
  }
  return out;
}

/// 节假日与调休: official presets one tap away, custom days off, and 调休
/// make-up days where the user chooses which day's classes run.
class R12HolidaysPage extends StatelessWidget {
  const R12HolidaysPage({super.key, required this.store, this.today});
  final P2Store store;
  final CalendarDate? today;

  CalendarDate get _today {
    final now = DateTime.now();
    return today ?? CalendarDate(now.year, now.month, now.day);
  }

  Future<void> _run(
    BuildContext context,
    Future<Object?> Function() job,
    String done,
  ) async {
    try {
      await job();
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(done), behavior: SnackBarBehavior.floating),
          );
      }
    } catch (error) {
      if (context.mounted) showP2Error(context, error);
    }
  }

  bool _recorded(R12HolidayPreset p) => store.preferences.holidays.any(
    (h) => !h.isMakeup && h.startIso == p.startIso && h.endIso == p.endIso,
  );

  Future<void> _importYear(BuildContext context, R12HolidayYear year) async {
    final todayIso = _today.iso;
    final pending = year.off
        .where((p) => !_recorded(p) && p.endIso.compareTo(todayIso) >= 0)
        .toList();
    if (pending.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('这一年的假期都已添加（或已过去）'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    await _run(context, () async {
      for (final p in pending) {
        await store.addHoliday(
          name: p.name,
          start: CalendarDate.parse(p.startIso),
          end: CalendarDate.parse(p.endIso),
        );
      }
      return null;
    }, '已添加 ${pending.length} 个假期，期间的课程已停课');
  }

  Future<void> _pickMakeup(BuildContext context, CalendarDate makeup) async {
    final candidates = r12MakeupCandidates(makeup);
    final palette = P2Palette.of(context);
    final follow = await showP2LiveBottomSheet<CalendarDate>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${r12DateLabel(makeup)} 补课',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '这天上哪一天的课？以学校通知为准。',
                style: TextStyle(fontSize: 13, color: palette.muted),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in candidates)
                    ActionChip(
                      label: Text(r12DateLabel(c)),
                      onPressed: () => Navigator.pop(sheet, c),
                    ),
                  for (var wd = 1; wd <= 5; wd++)
                    ActionChip(
                      avatar: const Icon(Icons.repeat_rounded, size: 16),
                      label: Text('按本周${_weekdays[wd - 1]}'),
                      onPressed: () => Navigator.pop(
                        sheet,
                        makeup.addDays(wd - makeup.weekday),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (follow == null || !context.mounted) return;
    await _run(
      context,
      () => store.addMakeup(name: '调休补课', date: makeup, follow: follow),
      '${r12DateLabel(makeup)} 将上 ${r12DateLabel(follow)} 的课',
    );
  }

  Future<void> _addCustom(BuildContext context) async {
    final result =
        await showP2LiveBottomSheet<(String, CalendarDate, CalendarDate)>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => _CustomHolidaySheet(start: _today),
        );
    if (result == null || !context.mounted) return;
    await _run(
      context,
      () => store.addHoliday(name: result.$1, start: result.$2, end: result.$3),
      '已添加「${result.$1.isEmpty ? '假期' : result.$1}」',
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final palette = P2Palette.of(context);
      final h = R11Tokens.horizontal(context);
      final todayIso = _today.iso;
      final records = [...store.preferences.holidays]
        ..sort((a, b) => a.startIso.compareTo(b.startIso));
      final upcoming = records
          .where((r) => r.endIso.compareTo(todayIso) >= 0)
          .toList();
      final past = records
          .where((r) => r.endIso.compareTo(todayIso) < 0)
          .toList();
      final years = r12HolidayYears
          .where((y) => y.year >= _today.year)
          .toList();
      Widget recordRow(R11Holiday r) {
        final s = CalendarDate.parse(r.startIso),
            e = CalendarDate.parse(r.endIso);
        final days = e.daysSince(s) + 1;
        return R11Row(
          key: Key('holiday-${r.id}'),
          icon: r.isMakeup
              ? Icons.swap_horiz_rounded
              : Icons.beach_access_outlined,
          iconColor: r.isMakeup ? palette.navSelected : null,
          title: r.isMakeup ? '${r12DateLabel(s)} 补课' : r.name,
          subtitle: r.isMakeup
              ? '上 ${r12DateLabel(CalendarDate.parse(r.followIso!))} 的课 · ${r.added.length} 节'
              : '${r12DateLabel(s)}${days > 1 ? ' – ${r12DateLabel(e)}' : ''} · $days 天 · 停 ${r.cancelled.length} 节',
          trailing: IconButton(
            tooltip: '删除并恢复课程',
            icon: Icon(Icons.delete_outline_rounded, color: palette.muted),
            onPressed: () =>
                _run(context, () => store.removeHoliday(r.id), '已删除，相关课程已恢复'),
          ),
        );
      }

      return P2BrandedScaffold(
        title: '节假日与调休',
        onBack: () => Navigator.maybePop(context),
        body: P2PageList(
          padding: EdgeInsets.fromLTRB(h, p2BackToolbarExtent + 8, h, 40),
          children: [
            const P2PageIntro(eyebrow: 'HOLIDAYS', title: '节假日与调休'),
            const SizedBox(height: 6),
            Text(
              '放假期间的课自动停课，首页显示“假期”；调休补课按你选的那天上课。删除即恢复。',
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: palette.muted,
              ),
            ),
            R11SectionTitle(
              '我的假期',
              action: '自定义',
              onAction: () => _addCustom(context),
            ),
            if (upcoming.isEmpty)
              R11Group(
                padding: const EdgeInsets.all(18),
                children: [
                  Text(
                    '还没有添加。可以一键导入下面的法定节假日。',
                    style: TextStyle(color: palette.muted, fontSize: 13.5),
                  ),
                ],
              )
            else
              R11Group(children: [for (final r in upcoming) recordRow(r)]),
            for (final y in years) ...[
              R11SectionTitle(
                '${y.year} 法定节假日',
                action: '全部添加',
                onAction: () => _importYear(context, y),
              ),
              R11Group(
                children: [
                  for (final p in y.off)
                    R11Row(
                      icon: _recorded(p)
                          ? Icons.check_circle_rounded
                          : Icons.add_circle_outline_rounded,
                      iconColor: _recorded(p) ? palette.navSelected : null,
                      title: p.name,
                      subtitle: p.startIso == p.endIso
                          ? r12DateLabel(CalendarDate.parse(p.startIso))
                          : '${r12DateLabel(CalendarDate.parse(p.startIso))} – ${r12DateLabel(CalendarDate.parse(p.endIso))}',
                      onTap: _recorded(p) || p.endIso.compareTo(todayIso) < 0
                          ? null
                          : () => _run(
                              context,
                              () => store.addHoliday(
                                name: p.name,
                                start: CalendarDate.parse(p.startIso),
                                end: CalendarDate.parse(p.endIso),
                              ),
                              '已添加${p.name}',
                            ),
                    ),
                  for (final m in y.makeup)
                    Builder(
                      builder: (context) {
                        final d = CalendarDate.parse(m);
                        final done = store.makeupOn(d) != null;
                        return R11Row(
                          icon: done
                              ? Icons.check_circle_rounded
                              : Icons.swap_horiz_rounded,
                          iconColor: done ? palette.navSelected : null,
                          title: '${r12DateLabel(d)} 调休上班',
                          subtitle: done ? '已设置补课' : '学校补课的话，点此选择上哪天的课',
                          onTap: done || m.compareTo(todayIso) < 0
                              ? null
                              : () => _pickMakeup(context, d),
                        );
                      },
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '来源：${y.source}',
                  style: TextStyle(fontSize: 11.5, color: palette.muted),
                ),
              ),
            ],
            if (past.isNotEmpty) ...[
              const R11SectionTitle('已过去'),
              R11Group(children: [for (final r in past) recordRow(r)]),
            ],
          ],
        ),
      );
    },
  );
}

class _CustomHolidaySheet extends StatefulWidget {
  const _CustomHolidaySheet({required this.start});
  final CalendarDate start;
  @override
  State<_CustomHolidaySheet> createState() => _CustomHolidaySheetState();
}

class _CustomHolidaySheetState extends State<_CustomHolidaySheet> {
  final _name = TextEditingController();
  late CalendarDate _start = widget.start;
  late CalendarDate _end = widget.start;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Widget _stepper(
    String label,
    CalendarDate value,
    ValueChanged<CalendarDate> onChanged,
  ) {
    final palette = P2Palette.of(context);
    return Row(
      children: [
        SizedBox(
          width: 44,
          child: Text(label, style: TextStyle(color: palette.muted)),
        ),
        IconButton(
          tooltip: '前一天',
          onPressed: () => onChanged(value.addDays(-1)),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: Text(
              '${value.year}年${r12DateLabel(value)}',
              key: ValueKey(value.iso),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: '后一天',
          onPressed: () => onChanged(value.addDays(1)),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      0,
      20,
      16 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '自定义假期',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _name,
          decoration: const InputDecoration(
            labelText: '名称（如 运动会、校庆）',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        _stepper(
          '开始',
          _start,
          (d) => setState(() {
            _start = d;
            if (_end.compareTo(d) < 0) _end = d;
          }),
        ),
        _stepper(
          '结束',
          _end,
          (d) => setState(() => _end = d.compareTo(_start) < 0 ? _start : d),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, (_name.text.trim(), _start, _end)),
          child: Text('添加 · ${_end.daysSince(_start) + 1} 天'),
        ),
      ],
    ),
  );
}
