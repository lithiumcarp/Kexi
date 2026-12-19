import 'package:flutter/material.dart';

import '../domain/calendar.dart';
import '../domain/occurrence_resolver.dart';
import '../local_preferences.dart';
import '../p2_forms.dart' show p2Weekdays;
import '../p2_palette.dart';
import 'r11_tokens.dart';

/// "今天" / "明天" / "后天" / "周一" / "11月9日" relative to [today].
String r11RelativeDay(CalendarDate today, CalendarDate day) {
  final diff = day.daysSince(today);
  if (diff == 0) return '今天';
  if (diff == 1) return '明天';
  if (diff == 2) return '后天';
  if (diff > 2 && diff < 7) return p2Weekdays[day.weekday - 1];
  return '${day.month}月${day.day}日';
}

/// Home state for a day without class (or once today's classes are done).
/// The next class is a quiet one-line hint; the day itself leads.
class R11RestDayCard extends StatelessWidget {
  const R11RestDayCard({
    super.key,
    required this.today,
    required this.finishedToday,
    required this.next,
    required this.empty,
    required this.onAdd,
    this.holiday,
    this.onOpenNext,
    this.termStart,
    this.termEnd,
  });

  /// Semester bounds; outside them the card explains 还没开学 / 学期已结束
  /// instead of "今天没有课" for months (R12 audit #2).
  final CalendarDate? termStart, termEnd;
  final CalendarDate today;
  final bool finishedToday, empty;
  final R11Holiday? holiday;
  final ResolvedOccurrence? next;
  final VoidCallback onAdd;
  final VoidCallback? onOpenNext;

  (IconData, String, String) get _copy {
    if (empty) {
      return (Icons.edit_calendar_rounded, '课表还空着', '添加第一门课，提醒和小组件会自动跟上');
    }
    final start = termStart, end = termEnd;
    if (start != null && today.daysSince(start) < 0) {
      final days = start.daysSince(today);
      return (
        Icons.event_available_rounded,
        '还没开学',
        '第 1 周从 ${start.month}月${start.day}日 开始 · 还有 $days 天',
      );
    }
    if (end != null && today.daysSince(end) > 0) {
      return (
        Icons.school_rounded,
        '学期已结束',
        '已于 ${end.month}月${end.day}日 结课 · 新学期可在课表集里设置',
      );
    }
    if (holiday != null) {
      return (
        Icons.celebration_rounded,
        '${holiday!.name} · 放假',
        '假期里的课已停上，提醒也不会响',
      );
    }
    if (finishedToday) {
      return (Icons.nightlight_round, '今天的课都上完了', '辛苦了，留点时间给自己');
    }
    final weekend = today.weekday >= 6;
    return weekend
        ? (Icons.weekend_rounded, '今天休息', '周末愉快，好好放松一下')
        : (Icons.local_cafe_rounded, '今天没有课', '难得的空白，做点喜欢的事吧');
  }

  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final (icon, title, line) = _copy;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final n = next;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(R11Tokens.radiusCard),
        border: Border.all(color: palette.line, width: .8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: reduced ? 1 : .6, end: 1),
                duration: reduced
                    ? Duration.zero
                    : const Duration(milliseconds: 520),
                curve: Curves.easeOutBack,
                builder: (context, v, child) => Transform.scale(
                  scale: v,
                  child: Opacity(opacity: v.clamp(0.0, 1.0), child: child),
                ),
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: palette.navSelected.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(icon, color: palette.navSelected, size: 25),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      line,
                      style: TextStyle(fontSize: 13, color: palette.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (empty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: TextButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('去添加课程'),
              ),
            )
          else if (n != null) ...[
            const SizedBox(height: 14),
            Divider(height: 1, color: palette.line),
            InkWell(
              key: const Key('home-next-hint'),
              onTap: onOpenNext,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 2),
                child: Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 16,
                      color: palette.muted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '下一节',
                      style: TextStyle(fontSize: 12.5, color: palette.muted),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: Color(n.colorValue ?? 0xFF6275AF),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${r11RelativeDay(today, n.actualDate)} ${formatClock(n.startMinute)} · ${n.title}${n.room == null ? '' : ' · ${n.room}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: palette.ink,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: palette.muted,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
