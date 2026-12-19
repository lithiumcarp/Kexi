import 'dart:math';

import 'package:flutter/material.dart';

const aiWelcomePrompts = <(IconData, String)>[
  (Icons.calendar_today_outlined, '明天的课程怎么安排？'),
  (Icons.view_agenda_outlined, '总结一下本周的课程'),
  (Icons.schedule_rounded, '这周什么时候有空？'),
  (Icons.today_rounded, '今天还剩哪些课程？'),
  (Icons.location_on_outlined, '下一节课在哪个教室？'),
  (Icons.date_range_rounded, '下周一有哪些课程？'),
  (Icons.free_breakfast_outlined, '本周哪天课程最少？'),
  (Icons.auto_stories_outlined, '帮我安排一份考前复习计划'),
  (Icons.lightbulb_outline_rounded, '如何提高上课记笔记的效率？'),
  (Icons.psychology_outlined, '学习时总是分心，该怎么办？'),
  (Icons.checklist_rounded, '帮我把学习目标拆成可执行的小步骤'),
  (Icons.chat_bubble_outline_rounded, '今天有点累，想和你聊一聊'),
];

List<(IconData, String)> aiPickWelcomePrompts({
  Random? random,
  List<(IconData, String)> previous = const [],
}) {
  final shuffled = [...aiWelcomePrompts]..shuffle(random ?? Random());
  final picked = shuffled.take(3).toList();
  if (previous.length == 3 && picked.every(previous.contains)) {
    picked[2] = shuffled.firstWhere((p) => !previous.contains(p));
  }
  return List.unmodifiable(picked);
}
