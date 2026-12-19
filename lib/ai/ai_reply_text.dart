import 'package:flutter/material.dart';

import '../p2_palette.dart';

/// Bounded basic formatting, no HTML, remote images, links or executable code.
/// Raw model text remains untouched in storage and network history.
TextSpan aiReplySpan(String raw, {P2Palette? palette}) {
  final source = raw
      .replaceAll(RegExp(r'^\s*[-*]\s+', multiLine: true), '• ')
      .replaceAll(RegExp(r'^>\s?', multiLine: true), '│ ');
  final pattern = RegExp(
    r'```[^\n]*\n[\s\S]*?```|^#{1,6}\s+[^\n]+|^│ [^\n]+|\*\*[^*\n]+\*\*|==[^=\n]+==|~~[^~\n]+~~|`[^`\n]+`|(?<!\*)\*[^*\n]+\*(?!\*)',
    multiLine: true,
  );
  final children = <TextSpan>[];
  var end = 0;
  for (final match in pattern.allMatches(source)) {
    if (match.start > end) {
      children.add(TextSpan(text: source.substring(end, match.start)));
    }
    final value = match[0]!;
    if (value.startsWith('```')) {
      children.add(
        TextSpan(
          text: value.substring(value.indexOf('\n') + 1, value.length - 3),
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 13,
            height: 1.6,
          ),
        ),
      );
    } else if (value.startsWith('#')) {
      children.add(
        TextSpan(
          text: value.replaceFirst(RegExp(r'^#{1,6}\s+'), ''),
          style: TextStyle(
            fontSize: 18,
            height: 1.5,
            fontWeight: FontWeight.w700,
            color: palette?.primary,
          ),
        ),
      );
    } else if (value.startsWith('│ ')) {
      children.add(
        TextSpan(
          text: value,
          style: TextStyle(color: palette?.muted, fontStyle: FontStyle.italic),
        ),
      );
    } else if (value.startsWith('**')) {
      children.add(
        TextSpan(
          text: value.substring(2, value.length - 2),
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: palette?.primary,
          ),
        ),
      );
    } else if (value.startsWith('==')) {
      children.add(
        TextSpan(
          text: value.substring(2, value.length - 2),
          style: TextStyle(
            color: palette?.primary,
            backgroundColor: palette?.selected,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    } else if (value.startsWith('~~')) {
      children.add(
        TextSpan(
          text: value.substring(2, value.length - 2),
          style: TextStyle(
            decoration: TextDecoration.lineThrough,
            color: palette?.muted,
          ),
        ),
      );
    } else if (value.startsWith('*')) {
      children.add(
        TextSpan(
          text: value.substring(1, value.length - 1),
          style: const TextStyle(fontStyle: FontStyle.italic),
        ),
      );
    } else {
      children.add(
        TextSpan(
          text: value.substring(1, value.length - 1),
          style: TextStyle(
            fontFamily: 'monospace',
            color: palette?.primary,
            backgroundColor: palette?.inset,
          ),
        ),
      );
    }
    end = match.end;
  }
  if (end < source.length) children.add(TextSpan(text: source.substring(end)));
  return TextSpan(children: children);
}
