import 'dart:convert';

import 'ai_ui_presentation.dart';

bool _plainOnly(String request) => RegExp(
  r'纯文本|纯文字|只用文字|只用文本|plain\s*text\s*only|text\s*only|(?:不要|不用|不使用).{0,6}(图表|卡片|智能\s*UI)',
  caseSensitive: false,
).hasMatch(request);

/// Fixed hints selected locally: no user text is promoted into system instructions.
String aiUiRequestHint(String request) {
  if (_plainOnly(request)) return '本次呈现偏好：遵守用户要求，仅用自然文字。';
  if (RegExp(r'对比|比较|区别|优缺点|优劣|差别').hasMatch(request)) {
    return '本次呈现偏好：对比表。优先用table呈现关键差别，必要时补一张结论卡。';
  }
  if (RegExp(r'占比|比例|分配|配比').hasMatch(request)) {
    return '本次呈现偏好：占比图。有已知数值用donut；建议值明确标注，无数值用对比卡。';
  }
  if (RegExp(r'趋势|变化|走势图|折线|走势').hasMatch(request)) {
    return '本次呈现偏好：趋势图。有按时间排序的已知数值用line，无数值不要编造数据。';
  }
  if (RegExp(r'清单|检查|准备什么|带什么|待办').hasMatch(request)) {
    return '本次呈现偏好：可勾选清单。用checklist帮助逐项核对。';
  }
  if (RegExp(r'计划|步骤|安排|复习|时间表|有什么课|哪些课|几节课').hasMatch(request)) {
    return '本次呈现偏好：时间线或计划卡。多项安排用timeline，课程信息先查询工具核实。';
  }
  if (RegExp(r'统计|汇总|总计|总结|分析|多少|图表|可视化').hasMatch(request)) {
    return '本次呈现偏好：概览与图表。用metrics提炼结论，有分类数值时用bars，勿虚构统计。';
  }
  if (RegExp(r'解释|讲解|原理|怎么理解|介绍|建议|方法|怎么做|如何').hasMatch(request)) {
    return '本次呈现偏好：重点富文本与分段解释。用rich突出核心词，较长内容可用tabs分原理和例子。';
  }
  return '本次呈现偏好：按内容主动选择组件；问候与单个事实直接用文字。';
}

/// Present ordinary structured replies as well as authoritative course results.
/// Never decorate edit proposals, incomplete fences, or explicit plain-text requests.
String aiSupplementScheduleUi(
  String source,
  List<Map<String, dynamic>> refs, {
  required String request,
}) {
  if (_plainOnly(request) ||
      source.contains('```kexi-ui') ||
      RegExp(r'```').allMatches(source).length.isOdd) {
    return source;
  }
  if (refs.isEmpty || !RegExp(r'课|教室|上课|安排').hasMatch(request)) {
    return aiPresentStructuredText(source, request: request);
  }
  final rows =
      refs
          .where(
            (r) =>
                r['name'] is String &&
                r['date'] is String &&
                r['start'] is int &&
                r['end'] is int &&
                (r['start'] as int) >= 0 &&
                (r['end'] as int) > (r['start'] as int) &&
                (r['end'] as int) <= 1440,
          )
          .toList()
        ..sort((a, b) {
          final day = (a['date'] as String).compareTo(b['date'] as String);
          return day == 0
              ? (a['start'] as int).compareTo(b['start'] as int)
              : day;
        });
  if (rows.isEmpty) return aiPresentStructuredText(source, request: request);
  String shorten(String s, int limit) =>
      String.fromCharCodes(s.runes.take(limit));
  String time(int minute) =>
      '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
  final node = {
    'type': 'timeline',
    'title': '已核对的课程',
    'summary': rows.length > 6 ? '展示本次查询的前6节课程。' : '来自当前课表的本次查询结果。',
    'items': [
      for (final r in rows.take(6))
        {
          'label':
              '${shorten(r['date'] as String, 10)} · ${time(r['start'] as int)}–${time(r['end'] as int)}',
          'title': shorten(r['name'] as String, 160),
          'detail': shorten(
            (r['room'] as String?)?.trim().isNotEmpty == true
                ? r['room'] as String
                : '未填写地点',
            120,
          ),
        },
    ],
  };
  const marker = '〔回答达到单次长度上限，可继续回答〕';
  final truncated = source.endsWith(marker);
  final body = truncated
      ? source.substring(0, source.length - marker.length).trimRight()
      : source;
  return '$body\n\n```kexi-ui\n${jsonEncode(node)}\n```'
      '${truncated ? '\n\n$marker' : ''}';
}
