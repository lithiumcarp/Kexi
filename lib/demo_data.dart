import 'package:flutter/material.dart';

/// Synthetic P0 layout data. These are not a user's term, classes, or defaults.
class DemoCourse {
  const DemoCourse({
    required this.id,
    required this.title,
    required this.day,
    required this.slot,
    required this.time,
    required this.room,
    required this.teacher,
    required this.tint,
  });

  final String id;
  final String title;
  final int day;
  final int slot;
  final String time;
  final String room;
  final String teacher;
  final Color tint;
}

const demoCourses = <DemoCourse>[
  DemoCourse(
    id: 'demo-monday-design',
    title: '交互设计导论',
    day: 0,
    slot: 0,
    time: '08:30–10:00',
    room: '示例教室 A',
    teacher: '演示教师',
    tint: Color(0xFFDCEBFF),
  ),
  DemoCourse(
    id: 'demo-tuesday-sport',
    title: '体育',
    day: 1,
    slot: 1,
    time: '10:15–11:45',
    room: '示例场地',
    teacher: '演示教师',
    tint: Color(0xFFE9E2F8),
  ),
  DemoCourse(
    id: 'demo-wednesday-research',
    title: '社会发展与公共议题研讨',
    day: 2,
    slot: 2,
    time: '11:55–12:35',
    room: '示例教室 B',
    teacher: '演示教师',
    tint: Color(0xFFE9F4E8),
  ),
  DemoCourse(
    id: 'demo-thursday-drawing',
    title: '素描基础',
    day: 3,
    slot: 0,
    time: '08:30–10:00',
    room: '示例画室',
    teacher: '演示教师',
    tint: Color(0xFFFFEADF),
  ),
  DemoCourse(
    id: 'demo-friday-music',
    title: '音乐鉴赏',
    day: 4,
    slot: 3,
    time: '14:30–16:00',
    room: '示例教室 C',
    teacher: '演示教师',
    tint: Color(0xFFE1EFF4),
  ),
];

DemoCourse? demoCourseAt(int day, int slot) {
  for (final course in demoCourses) {
    if (course.day == day && course.slot == slot) return course;
  }
  return null;
}

const demoDays = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
const demoSlots = <String>['1–2', '3–4', '5–6', '7–8', '9–10', '11–12'];
const demoSlotTimes = <String>[
  '08:30',
  '10:15',
  '11:55',
  '14:30',
  '16:15',
  '19:30',
];
