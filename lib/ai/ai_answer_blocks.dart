import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../p2_palette.dart';
import 'ai_reply_text.dart';
import 'ai_ui_protocol.dart';

/// Small bounded block parser. No HTML execution, remote media or dependencies.
sealed class AiAnswerBlock {
  const AiAnswerBlock();
}

class AiTextBlock extends AiAnswerBlock {
  const AiTextBlock(this.text);
  final String text;
}

class AiCodeBlock extends AiAnswerBlock {
  const AiCodeBlock(this.language, this.text);
  final String language, text;
}

class AiUiBlock extends AiAnswerBlock {
  const AiUiBlock(this.node);
  final AiUiNode? node;
}

class AiTableBlock extends AiAnswerBlock {
  const AiTableBlock(this.rows, this.alignments);
  final List<List<String>> rows;
  final List<TextAlign> alignments;
}

List<String> _cells(String line) {
  var text = line.trim();
  if (text.startsWith('|')) text = text.substring(1);
  if (text.endsWith('|') && !text.endsWith(r'\|')) {
    text = text.substring(0, text.length - 1);
  }
  final cells = <String>[];
  var buffer = StringBuffer(), code = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (c == r'\' && i + 1 < text.length && text[i + 1] == '|') {
      buffer.write('|');
      i++;
      continue;
    }
    if (c == '`') code = !code;
    if (c == '|' && !code) {
      cells.add(buffer.toString().trim());
      buffer = StringBuffer();
    } else {
      buffer.write(c);
    }
  }
  cells.add(buffer.toString().trim());
  return cells;
}

List<AiAnswerBlock> aiAnswerBlocks(String source, {bool streaming = false}) {
  final lines = source.split('\n');
  final blocks = <AiAnswerBlock>[];
  final paragraph = <String>[];
  var uiCount = 0;
  void flush() {
    if (paragraph.isNotEmpty) {
      final text = paragraph.join('\n');
      if (text.trim().isNotEmpty) blocks.add(AiTextBlock(text));
      paragraph.clear();
    }
  }

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.trimLeft().startsWith('```')) {
      flush();
      final language = line.trim().substring(3).trim();
      final body = <String>[];
      while (++i < lines.length && !lines[i].trimLeft().startsWith('```')) {
        body.add(lines[i]);
      }
      final raw = body.join('\n');
      if (language == 'kexi-ui' ||
          (streaming &&
              i >= lines.length &&
              language.isNotEmpty &&
              'kexi-ui'.startsWith(language))) {
        final node = aiParseUiNode(raw);
        if (node != null && uiCount++ < 8) {
          blocks.add(AiUiBlock(node));
        } else if (streaming && i >= lines.length) {
          blocks.add(const AiUiBlock(null));
        } else {
          // Keep a readable fallback and allow manual inspection/copy of the
          // original payload instead of throwing or running unknown content.
          blocks.add(AiTextBlock(aiUiPlainText('```kexi-ui\n$raw\n```')));
        }
      } else {
        blocks.add(AiCodeBlock(language, raw));
      }
      continue;
    }
    if (line.contains('|') && i + 1 < lines.length) {
      final header = _cells(line), separators = _cells(lines[i + 1]);
      if (header.length >= 2 &&
          header.length <= 12 &&
          separators.length == header.length &&
          separators.every((s) => RegExp(r'^:?-{3,}:?$').hasMatch(s))) {
        flush();
        i++;
        final rows = <List<String>>[header];
        // Beyond this bound keep the remaining source visible as plain text.
        while (i + 1 < lines.length &&
            lines[i + 1].contains('|') &&
            rows.length < 160) {
          final cells = _cells(lines[i + 1]);
          if (cells.length != header.length) break;
          rows.add(cells);
          i++;
        }
        blocks.add(
          AiTableBlock(rows, [
            for (final s in separators)
              s.startsWith(':') && s.endsWith(':')
                  ? TextAlign.center
                  : s.endsWith(':')
                  ? TextAlign.right
                  : TextAlign.left,
          ]),
        );
        continue;
      }
    }
    paragraph.add(line);
  }
  flush();
  return blocks;
}

class AiAnswerTable extends StatelessWidget {
  const AiAnswerTable({super.key, required this.block, required this.style});
  final AiTableBlock block;
  final TextStyle style;
  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: p.muted.withValues(alpha: .18)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: LayoutBuilder(
            builder: (context, limits) {
              final count = block.rows.first.length;
              final width =
                  (limits.maxWidth / count).clamp(120.0, 240.0) * count;
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: width,
                  child: Table(
                    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                    border: TableBorder(
                      horizontalInside: BorderSide(
                        color: p.muted.withValues(alpha: .12),
                      ),
                    ),
                    children: [
                      for (var row = 0; row < block.rows.length; row++)
                        TableRow(
                          decoration: BoxDecoration(
                            color: row == 0
                                ? p.selected
                                : row.isEven
                                ? p.muted.withValues(alpha: .04)
                                : Colors.transparent,
                          ),
                          children: [
                            for (var col = 0; col < count; col++)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Text.rich(
                                  aiReplySpan(block.rows[row][col]),
                                  textAlign: block.alignments[col],
                                  style: style.copyWith(
                                    fontSize: 14,
                                    fontWeight: row == 0
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                  ),
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class AiAnswerCode extends StatelessWidget {
  const AiAnswerCode({super.key, required this.block, required this.style});
  final AiCodeBlock block;
  final TextStyle style;
  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: p.muted.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 14, right: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    block.language.isEmpty ? '代码' : block.language,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.muted, fontSize: 12),
                  ),
                ),
                IconButton(
                  tooltip: '复制代码',
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  onPressed: () =>
                      Clipboard.setData(ClipboardData(text: block.text)),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Text(
              block.text,
              style: style.copyWith(fontFamily: 'monospace', fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
