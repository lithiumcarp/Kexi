import 'package:flutter/material.dart';

import '../p2_palette.dart';
import 'ai_controller.dart';
import 'ai_ui_selector.dart';

/// Only this tiny overlay listens to request state, not streamed answer text.
class AiOrbFeedback extends StatelessWidget {
  const AiOrbFeedback({super.key, required this.ai, required this.child});
  final AiController ai;
  final Widget child;

  @override
  Widget build(BuildContext context) => AiUiSelector(
    source: ai,
    select: () => (ai.busy, ai.phase, ai.configuring, ai.completion),
    builder: (context, _) {
      final p = P2Palette.of(context);
      final reduce = MediaQuery.disableAnimationsOf(context);
      final working = ai.busy || ai.configuring;
      final event = ai.completion;
      final visible = working || event != null;
      final status = working
          ? ai.configuring
                ? '正在保存修改'
                : ai.phase
          : event?.title ?? '';
      final icon = working
          ? ai.configuring ||
                    status.contains('操作') ||
                    status.contains('保存') ||
                    status.contains('校验')
                ? Icons.tune_rounded
                : status.contains('思考')
                ? Icons.psychology_alt_rounded
                : status.contains('生成') || status.contains('整理')
                ? Icons.edit_note_rounded
                : Icons.sync_rounded
          : switch (event?.kind) {
              AiCompletionKind.failure => Icons.priority_high_rounded,
              AiCompletionKind.approval => Icons.pending_actions_rounded,
              _ => Icons.check_rounded,
            };
      final color = !working && event?.kind == AiCompletionKind.failure
          ? Theme.of(context).colorScheme.error
          : p.primary;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          child,
          if (working)
            Positioned.fill(
              left: -3,
              top: -3,
              right: -3,
              bottom: -3,
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CircularProgressIndicator(
                    value: reduce ? .72 : null,
                    color: p.primary.withValues(alpha: .72),
                    backgroundColor: p.primary.withValues(alpha: .10),
                    strokeWidth: 1.8,
                    strokeCap: StrokeCap.round,
                  ),
                ),
              ),
            ),
          if (visible)
            Positioned(
              right: -2,
              bottom: -2,
              child: IgnorePointer(
                child: Semantics(
                  key: const Key('ai-orb-status'),
                  label: '课汐助手：$status',
                  liveRegion: true,
                  child: Container(
                    width: 21,
                    height: 21,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color,
                      border: Border.all(color: p.background, width: 2),
                    ),
                    child: AnimatedSwitcher(
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      switchInCurve: Curves.easeOutCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween(begin: .8, end: 1.0).animate(animation),
                          child: child,
                        ),
                      ),
                      child: Icon(
                        icon,
                        key: ValueKey(icon),
                        size: 12,
                        color: p.scheme.onPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
