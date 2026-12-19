import 'package:flutter/material.dart';

import '../p2_palette.dart';
import '../p2_motion.dart';
import 'ai_ui_protocol.dart';
import 'ai_ui_charts.dart';
import 'ai_ui_progress.dart';
import 'ai_ui_interactions.dart';
import 'ai_reply_text.dart';
import 'ai_answer_blocks.dart';

/// Native surfaces inherit the app palette. No WebView, blur or model styling.
class AiUiSurface extends StatelessWidget {
  const AiUiSurface({super.key, required this.node, this.onFollowUp});
  final AiUiNode node;
  final ValueChanged<String>? onFollowUp;
  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    final items = (node.data['items'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    final bodyStyle = TextStyle(fontSize: 14, height: 1.55, color: p.ink);
    // Presentation metadata from local fallbacks is not answer content.
    // Keep the protocol, readable copies and genuine summaries untouched.
    final showTitle =
        !({'card', 'rich'}.contains(node.type) &&
            {'解答要点', '重点解读'}.contains(node.title));
    final showSummary =
        node.summary.trim().isNotEmpty &&
        !{'要点解读', '按步骤展开', '逐项检查与准备'}.contains(node.summary) &&
        node.summary != node.data['body'] &&
        (!showTitle || node.summary != node.title);
    final tone = node.data['tone'];
    final accent = switch (tone) {
      'positive' => p.dark ? const Color(0xFF8ED5AA) : const Color(0xFF23633F),
      'warning' => p.dark ? const Color(0xFFEDC274) : const Color(0xFF835300),
      'neutral' => p.muted,
      _ => p.primary,
    };
    Widget text(String s, {bool strong = false, bool muted = false}) => Text(
      s,
      style: bodyStyle.copyWith(
        color: muted ? p.muted : p.ink,
        fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
      ),
    );
    final Widget body;
    switch (node.type) {
      case 'card':
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (node.data['tag'] case final String tag) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: p.selected,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  tag,
                  style: TextStyle(
                    fontSize: 12,
                    color: p.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Text.rich(
              aiReplySpan(node.data['body'] as String, palette: p),
              style: bodyStyle,
            ),
          ],
        );
      case 'metrics':
        body = LayoutBuilder(
          builder: (context, limits) {
            final columns =
                limits.maxWidth >= 260 &&
                    MediaQuery.textScalerOf(context).scale(14) < 22
                ? 2
                : 1;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final item in items)
                  SizedBox(
                    width: (limits.maxWidth - 12 * (columns - 1)) / columns,
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: p.inset,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          text(item['label'] as String, muted: true),
                          const SizedBox(height: 6),
                          Text(
                            item['value'] as String,
                            style: TextStyle(
                              fontSize: 27,
                              height: 1.2,
                              color: p.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (item['detail'] case final String detail) ...[
                            const SizedBox(height: 6),
                            text(detail, muted: true),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      case 'timeline':
        body = Column(
          children: [
            for (var i = 0; i < items.length; i++)
              CustomPaint(
                painter: _TimelinePainter(
                  p.primary,
                  p.line,
                  i != items.length - 1,
                ),
                child: Padding(
                  padding: EdgeInsets.only(
                    left: 28,
                    bottom: i == items.length - 1 ? 0 : 20,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          items[i]['label'] as String,
                          style: TextStyle(
                            fontSize: 12,
                            color: p.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        text(items[i]['title'] as String, strong: true),
                        if (items[i]['detail'] case final String detail)
                          text(detail, muted: true),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      case 'bars' || 'line' || 'donut':
        body = AiUiChart(node: node);
      case 'progress':
        body = AiUiProgress(node: node);
      case 'rich' || 'checklist' || 'tabs':
        body = AiUiInteraction(node: node);
      case 'table':
        body = AiAnswerTable(
          block: AiTableBlock(
            [
              (node.data['columns'] as List).cast<String>(),
              for (final r in node.data['rows'] as List)
                (r as List).cast<String>(),
            ],
            List.filled((node.data['columns'] as List).length, TextAlign.left),
          ),
          style: bodyStyle,
        );
      case 'choices':
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton(
                  onPressed: onFollowUp == null
                      ? null
                      : () => onFollowUp!(item['prompt'] as String),
                  style: OutlinedButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    foregroundColor: p.primary,
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    side: BorderSide(color: p.line),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item['label'] as String,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item['prompt'] as String,
                              style: TextStyle(fontSize: 12, color: p.muted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.north_east_rounded, size: 16),
                    ],
                  ),
                ),
              ),
          ],
        );
      default:
        body = text(node.summary);
    }
    return RepaintBoundary(
      child: Container(
        key: ValueKey('ai-ui-${node.type}'),
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: tone == null
                ? p.line.withValues(alpha: .65)
                : accent.withValues(alpha: .35),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showTitle)
              Row(
                children: [
                  if (tone != null) ...[
                    Icon(
                      tone == 'positive'
                          ? Icons.check_circle_outline_rounded
                          : tone == 'warning'
                          ? Icons.info_outline_rounded
                          : Icons.lightbulb_outline_rounded,
                      color: accent,
                      size: 21,
                    ),
                    const SizedBox(width: 9),
                  ],
                  Expanded(
                    child: Text(
                      node.title,
                      style: TextStyle(
                        fontSize: 17,
                        height: 1.35,
                        color: p.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            if (showSummary) ...[
              if (showTitle) const SizedBox(height: 6),
              text(node.summary, muted: true),
            ],
            if (showTitle || showSummary) const SizedBox(height: 14),
            body,
          ],
        ),
      ),
    );
  }
}

class AiUiArrival extends StatefulWidget {
  const AiUiArrival({super.key, required this.animate, required this.child});
  final bool animate;
  final Widget child;
  @override
  State<AiUiArrival> createState() => _ArrivalState();
}

class _ArrivalState extends State<AiUiArrival> {
  late final animate = widget.animate;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(
      begin: animate && !MediaQuery.disableAnimationsOf(context) ? 0 : 1,
      end: 1,
    ),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220),
    curve: P2Motion.arrival,
    child: widget.child,
    builder: (_, t, child) => Opacity(
      opacity: t.clamp(0, 1),
      child: Transform.translate(offset: Offset(0, 5 * (1 - t)), child: child),
    ),
  );
}

class _TimelinePainter extends CustomPainter {
  const _TimelinePainter(this.primary, this.line, this.connected);
  final Color primary, line;
  final bool connected;
  @override
  void paint(Canvas canvas, Size size) {
    if (connected) {
      canvas.drawLine(
        const Offset(5, 12),
        Offset(5, size.height),
        Paint()
          ..color = line
          ..strokeWidth = 1,
      );
    }
    canvas.drawCircle(const Offset(5, 8), 4, Paint()..color = primary);
  }

  @override
  bool shouldRepaint(covariant _TimelinePainter old) =>
      primary != old.primary || line != old.line || connected != old.connected;
}
