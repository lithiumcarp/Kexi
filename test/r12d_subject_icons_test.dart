import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/r11/r11_tokens.dart';
import 'package:flutter/material.dart';
import 'package:ruqiclass_p0/r12/ink.dart';

void main() {
  test('course names map to subject icons', () {
    const cases = {
      '经济数学1': 'calculator', '大学英语（一）1': 'language', '大学体育1': 'dumbbell',
      '形势与政策1': 'politics', '微观经济学': 'chart', '早读': 'morning', '篮球': 'basketball',
      '法语入门': 'language', '经济法': 'scale', 'C语言程序设计': 'code', '数据结构': 'code',
      '大学物理': 'atom', '概率论与数理统计': 'stats', '军事理论': 'military', '大学生心理健康': 'brain',
      '中国近现代史纲要': 'politics', '人工智能导论': 'ai', '基础会计': 'accounting', '随便什么课': 'book',
    };
    cases.forEach((name, key) => expect(R11SubjectIcons.guess(name), key, reason: name));
    // Every group key exists and every entry is in exactly one group.
    final grouped = [for (final g in R11SubjectIcons.groups) ...g.$2];
    expect(grouped.toSet().length, grouped.length);
    expect(grouped.toSet(), R11SubjectIcons.entries.keys.toSet());
    // A chosen key wins over the name.
    expect(R11SubjectIcons.keyFor('music', '高等数学'), 'music');
    expect(R11SubjectIcons.keyFor('nope', '高等数学'), 'calculator');
  });

  test('pastel course colours become readable ink', () {
    const surface = Color(0xFFFFFFFF);
    for (final c in const [Color(0xFFE6F0FF), Color(0xFFF3E8FF), Color(0xFFE8F7EE), Color(0xFFFFEFE2)]) {
      final ink = r12Ink(c, surface);
      final l1 = ink.computeLuminance(), l2 = surface.computeLuminance();
      expect((l2 + .05) / (l1 + .05), greaterThanOrEqualTo(4.5));
      expect((HSLColor.fromColor(ink).hue - HSLColor.fromColor(c).hue).abs(), lessThan(2));
    }
    expect(r12Ink(const Color(0xFF1E3A8A), surface), const Color(0xFF1E3A8A));
  });
}
