import 'package:flutter/material.dart';

import 'course_hero.dart';
import 'demo_data.dart';

class WeekGrid extends StatelessWidget {
  const WeekGrid({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? const Color(0xFFF1F6FF) : const Color(0xFF334C73);
    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF192A42) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: dark ? const Color(0xFF334864) : const Color(0xFFDDE8F8),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4E7FBC).withValues(alpha: dark ? 0 : 0.08),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: 46),
              for (var day = 0; day < 7; day++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: Container(
                      key: ValueKey('day-$day'),
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: day == 0
                            ? (dark
                                  ? const Color(0xFF294A78)
                                  : const Color(0xFFEAF2FF))
                            : (dark
                                  ? const Color(0xFF233650)
                                  : const Color(0xFFF5F8FD)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        demoDays[day],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: day == 0 ? const Color(0xFF4E83D9) : ink,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          for (var slot = 0; slot < demoSlots.length; slot++)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 46,
                  height: 90,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        demoSlots[slot],
                        style: TextStyle(
                          color: ink,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        demoSlotTimes[slot],
                        style: TextStyle(
                          color: ink.withValues(alpha: 0.65),
                          fontSize: 8,
                        ),
                      ),
                    ],
                  ),
                ),
                for (var day = 0; day < 7; day++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 1,
                        vertical: 2,
                      ),
                      child: _WeekCell(day: day, slot: slot, dark: dark),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _WeekCell extends StatelessWidget {
  const _WeekCell({required this.day, required this.slot, required this.dark});

  final int day;
  final int slot;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final course = demoCourseAt(day, slot);
    if (course != null) {
      return CourseHeroCard(
        key: ValueKey('grid-${course.id}'),
        course: course,
        heroTag: 'grid-${course.id}',
        height: 86,
      );
    }
    return Container(
      height: 86,
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF21344D) : const Color(0xFFF7FAFE),
        borderRadius: BorderRadius.circular(15),
      ),
    );
  }
}
