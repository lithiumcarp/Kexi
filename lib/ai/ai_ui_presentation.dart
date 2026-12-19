import 'dart:convert';

import 'ai_ui_protocol.dart';

/// Complete-response fallback. Reuses only existing text, never generates facts
/// or runs another inference. Fail closed to the original Markdown on any limit.
String aiPresentStructuredText(String source, {required String request}) {
  if (source.length > 24000 ||
      source.contains('```') ||
      source.contains('~~~') ||
      source.contains('〔回答未完成〕') ||
      RegExp(r'^\s*\|?\s*:?-{3,}', multiLine: true).hasMatch(source)) {
    return source;
  }
  const marker = '〔回答达到单次长度上限，可继续回答〕';
  final truncated = source.endsWith(marker);
  final body =
      (truncated ? source.substring(0, source.length - marker.length) : source)
          .trim();
  String finish(String value) => '$value${truncated ? '\n\n$marker' : ''}';
  String? fence(Map<String, dynamic> node) {
    final json = jsonEncode(node);
    return aiParseUiNode(json) == null ? null : '```kexi-ui\n$json\n```';
  }

  // Heading-delimited prose becomes a small set of cards. Preserve both the
  // introduction and the full section bodies; do not hide them behind tabs.
  final headings = RegExp(
    r'^#{1,4}\s+(.+?)\s*#*\s*$',
    multiLine: true,
  ).allMatches(body).toList();
  if (headings.isNotEmpty) {
    if (headings.length > 3) return source;
    final parts = <String>[body.substring(0, headings.first.start).trimRight()];
    for (var i = 0; i < headings.length; i++) {
      final content = body
          .substring(
            headings[i].end,
            i + 1 < headings.length ? headings[i + 1].start : body.length,
          )
          .trim();
      final encoded = fence({
        'type': 'card',
        'title': headings[i][1],
        'summary': '要点解读',
        'body': content,
        'tone': 'accent',
      });
      if (encoded == null) return source;
      parts.add(encoded);
    }
    return finish(parts.where((p) => p.isNotEmpty).join('\n\n'));
  }

  final lines = body.split('\n');
  final itemPattern = RegExp(r'^(?:[-*+]|\d+[.)、])\s+(.+)$');
  final indexes = <int>[
    for (var i = 0; i < lines.length; i++)
      if (itemPattern.hasMatch(lines[i])) i,
  ];
  if (indexes.length > 8) return source;
  if (indexes.length >= 2) {
    // Only a flat contiguous list is unambiguous. Nested lists, annotations,
    // code and existing completion marks must retain their Markdown meaning.
    final region = lines.sublist(indexes.first, indexes.last + 1);
    if (region.any(
      (line) => line.trim().isNotEmpty && !itemPattern.hasMatch(line),
    )) {
      return source;
    }
    final items = indexes
        .map((i) => itemPattern.firstMatch(lines[i])![1]!)
        .toList();
    if (items.any((s) => s.startsWith('['))) return source;
    final checklist = RegExp(r'清单|准备|检查|带什么|待办').hasMatch(request);
    final timeline = RegExp(r'计划|步骤|安排|复习|流程|怎么做|如何').hasMatch(request);
    if (checklist || timeline) {
      final encoded = fence({
        'type': checklist ? 'checklist' : 'timeline',
        'title': checklist ? '准备清单' : '行动步骤',
        'summary': checklist ? '逐项检查与准备' : '按步骤展开',
        'items': [
          for (var i = 0; i < items.length; i++)
            checklist
                ? {'label': items[i]}
                : {'label': '第${i + 1}步', 'title': items[i]},
        ],
      });
      if (encoded == null) return source;
      return finish(
        [
          lines.take(indexes.first).join('\n').trimRight(),
          encoded,
          lines.skip(indexes.last + 1).join('\n').trimLeft(),
        ].where((p) => p.isNotEmpty).join('\n\n'),
      );
    }
  }

  // A substantive multi-paragraph answer should also have a dependable visual
  // fallback. Its first paragraph is the summary, the rest remains verbatim.
  final paragraphs = body.split(RegExp(r'\n\s*\n'));
  if (body.length >= 80 &&
      paragraphs.length >= 2 &&
      paragraphs.first.length <= 600) {
    final encoded = fence({
      'type': 'card',
      'title': '解答要点',
      'summary': paragraphs.first,
      'body': paragraphs.skip(1).join('\n\n'),
      'tone': 'accent',
    });
    if (encoded != null) return finish(encoded);
  }
  if (paragraphs.length == 1 && body.length >= 120) {
    final sentence = RegExp(r'^.{1,200}?[。！？!?]').firstMatch(body);
    if (sentence != null && body.length - sentence.end >= 30) {
      final rest = body.substring(sentence.end).trimLeft();
      final runs = <Map<String, String>>[];
      void add(String text, String style) {
        // Split at code-point boundaries so emoji/extended characters survive.
        final points = text.runes.toList();
        for (var i = 0; i < points.length; i += 300) {
          runs.add({
            'text': String.fromCharCodes(points.skip(i).take(300)),
            'style': style,
          });
        }
      }

      var offset = 0;
      for (final m in RegExp(r'\*\*([^*\n]+)\*\*').allMatches(rest)) {
        add(rest.substring(offset, m.start), 'body');
        add(m[1]!, 'accent');
        offset = m.end;
      }
      add(rest.substring(offset), 'body');
      final encoded = fence({
        'type': 'rich',
        'title': '重点解读',
        'summary': sentence[0],
        'runs': runs,
      });
      if (encoded != null) return finish(encoded);
    }
  }
  return source;
}
