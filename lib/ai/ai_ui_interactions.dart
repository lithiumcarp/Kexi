import 'package:flutter/material.dart';

import '../p2_motion.dart';
import '../p2_palette.dart';
import 'ai_reply_text.dart';
import 'ai_ui_protocol.dart';

/// Local presentation controls have no course, persistence or model callbacks.
class AiUiInteraction extends StatefulWidget {
  const AiUiInteraction({super.key, required this.node});
  final AiUiNode node;

  @override
  State<AiUiInteraction> createState() => _AiUiInteractionState();
}

class _AiUiInteractionState extends State<AiUiInteraction> {
  final _checked = <int>{};
  var _selected = 0;

  @override
  void didUpdateWidget(AiUiInteraction oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.node.signature != widget.node.signature ||
        oldWidget.node.type != widget.node.type) {
      _checked.clear();
      _selected = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : P2Motion.exit;
    final style = TextStyle(fontSize: 14, height: 1.55, color: p.ink);
    final items = (widget.node.data['items'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    switch (widget.node.type) {
      case 'rich':
        return Text.rich(
          TextSpan(
            children: [
              for (final run
                  in (widget.node.data['runs'] as List)
                      .cast<Map<String, dynamic>>())
                TextSpan(
                  text: run['text'] as String,
                  style: _runStyle(run['style'] as String, p, style),
                ),
            ],
          ),
          key: const ValueKey('ai-rich-runs'),
          style: style,
        );
      case 'checklist':
        final count = _checked.where((index) => index < items.length).length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('本页进度', style: style.copyWith(color: p.muted)),
                ),
                Text(
                  '$count / ${items.length}',
                  style: style.copyWith(color: p.primary),
                ),
              ],
            ),
            const SizedBox(height: 7),
            Semantics(
              label: '本页清单进度',
              value: '已勾选 $count 项，共 ${items.length} 项',
              child: TweenAnimationBuilder<double>(
                tween: Tween(
                  begin: 0,
                  end: items.isEmpty ? 0 : count / items.length,
                ),
                duration: duration,
                curve: P2Motion.glide,
                builder: (context, value, child) => ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: SizedBox(
                    height: 5,
                    child: ColoredBox(
                      color: p.inset,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: value,
                          child: ColoredBox(
                            color: p.primary,
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < items.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Semantics(
                  checked: _checked.contains(i),
                  child: OutlinedButton(
                    onPressed: () => setState(() {
                      if (!_checked.add(i)) _checked.remove(i);
                    }),
                    style: _buttonStyle(p, duration, _checked.contains(i)),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                            _checked.contains(i)
                                ? Icons.check_box_rounded
                                : Icons.check_box_outline_blank_rounded,
                            size: 20,
                            color: _checked.contains(i) ? p.primary : p.muted,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(items[i]['label'] as String, style: style),
                              if (items[i]['detail'] case final String detail)
                                Text(
                                  detail,
                                  style: style.copyWith(
                                    fontSize: 12,
                                    color: p.muted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Text(
              '仅本页勾选，不会修改课表',
              style: style.copyWith(fontSize: 12, color: p.muted),
            ),
          ],
        );
      case 'tabs':
        if (items.isEmpty) return const SizedBox.shrink();
        final selected = _selected.clamp(0, items.length - 1);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, limits) {
                // Stack large labels rather than clipping or adding a scroll view.
                final columns =
                    limits.maxWidth >= 260 &&
                        MediaQuery.textScalerOf(context).scale(14) < 22
                    ? 2
                    : 1;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      SizedBox(
                        width: (limits.maxWidth - 8 * (columns - 1)) / columns,
                        child: Semantics(
                          selected: selected == i,
                          child: OutlinedButton(
                            onPressed: () => setState(() => _selected = i),
                            style: _buttonStyle(p, duration, selected == i),
                            child: Text(
                              items[i]['label'] as String,
                              textAlign: TextAlign.center,
                              style: style.copyWith(
                                fontWeight: selected == i
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: selected == i ? p.primary : p.ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            AnimatedSwitcher(
              duration: duration,
              switchInCurve: P2Motion.arrival,
              switchOutCurve: P2Motion.departure,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(.025, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: Text.rich(
                aiReplySpan(items[selected]['body'] as String, palette: p),
                key: ValueKey((widget.node.signature, selected)),
                style: style,
              ),
            ),
          ],
        );
      default:
        return const SizedBox.shrink();
    }
  }

  ButtonStyle _buttonStyle(P2Palette p, Duration duration, bool selected) =>
      OutlinedButton.styleFrom(
        animationDuration: duration,
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        foregroundColor: p.primary,
        backgroundColor: selected ? p.selected : p.surface,
        side: BorderSide(color: selected ? p.primary : p.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      );

  TextStyle _runStyle(String name, P2Palette p, TextStyle base) =>
      switch (name) {
        'strong' => base.copyWith(fontWeight: FontWeight.w700),
        'accent' => base.copyWith(
          color: p.primary,
          fontWeight: FontWeight.w600,
        ),
        'positive' => base.copyWith(
          color: p.dark ? const Color(0xFF8ED5AA) : const Color(0xFF23633F),
        ),
        'warning' => base.copyWith(
          color: p.dark ? const Color(0xFFEDC274) : const Color(0xFF835300),
        ),
        'muted' => base.copyWith(color: p.muted),
        'code' => base.copyWith(fontFamily: 'monospace', color: p.primary),
        _ => base,
      };
}
