import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../p2_palette.dart';
import 'ai_voice_controller.dart';

/// Only the small waveform repaints at capture rate; no backdrop blur or ticker.
class AiVoiceOverlay extends StatelessWidget {
  const AiVoiceOverlay({super.key, required this.voice, required this.onOpen});
  final AiVoiceController voice;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: voice,
    builder: (context, _) {
      final palette = P2Palette.of(context);
      final reduce = MediaQuery.disableAnimationsOf(context);
      final cancel = voice.cancelArmed;
      final accent = cancel
          ? Theme.of(context).colorScheme.error
          : palette.primary;
      final listening = voice.phase == AiVoicePhase.listening;
      final label = cancel
          ? '松手取消'
          : switch (voice.phase) {
              AiVoicePhase.listening => '正在聆听',
              _ => voice.message,
            };
      return AnimatedSwitcher(
        duration: reduce ? Duration.zero : const Duration(milliseconds: 260),
        reverseDuration: reduce
            ? Duration.zero
            : const Duration(milliseconds: 180),
        switchInCurve: const Cubic(.16, 1, .3, 1),
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .045),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: !voice.visible
            ? const SizedBox.shrink(key: ValueKey('voice-hidden'))
            : Stack(
                key: const ValueKey('voice-visible'),
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (voice.active) {
                          voice.cancel(feedback: true);
                        } else {
                          voice.dismiss();
                        }
                      },
                      child: const ColoredBox(color: Colors.transparent),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      key: const Key('ai-voice-panel'),
                      padding: const EdgeInsets.fromLTRB(24, 70, 24, 20),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0, .25, 1],
                          colors: [
                            palette.background.withValues(alpha: 0),
                            palette.background.withValues(alpha: .95),
                            palette.background,
                          ],
                        ),
                      ),
                      child: SafeArea(
                        top: false,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (listening) ...[
                              _RecordingDeadline(
                                seconds: voice.remainingSeconds,
                              ),
                              const SizedBox(height: 18),
                            ],
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 520),
                              child: Text(
                                voice.transcript.isEmpty
                                    ? (listening ? '想问什么，直接说吧' : '')
                                    : voice.transcript,
                                key: const Key('ai-voice-transcript'),
                                textAlign: TextAlign.center,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w500,
                                  height: 1.45,
                                  color: cancel ? palette.muted : palette.ink,
                                ),
                              ),
                            ),
                            const SizedBox(height: 22),
                            RepaintBoundary(
                              child: SizedBox(
                                height: 28,
                                width: 146,
                                child: CustomPaint(
                                  painter: _VoiceWavePainter(
                                    level: listening && !cancel
                                        ? voice.level
                                        : 0,
                                    color: accent,
                                    reduce: reduce,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Semantics(
                              liveRegion: true,
                              child: AnimatedSwitcher(
                                duration: reduce
                                    ? Duration.zero
                                    : const Duration(milliseconds: 180),
                                child: Text(
                                  label,
                                  key: ValueKey(label),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: accent,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 7),
                            Text(
                              listening
                                  ? '松手发送 · 上滑取消 · 最长 30 秒'
                                  : voice.phase == AiVoicePhase.preparing
                                  ? '连接成功后会轻震提示'
                                  : voice.phase == AiVoicePhase.finalizing
                                  ? '确认完整文字后再交给助手'
                                  : '课汐助手',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.5,
                                color: palette.muted,
                              ),
                            ),
                            const SizedBox(height: 14),
                            if (voice.phase == AiVoicePhase.submitted)
                              TextButton.icon(
                                onPressed: onOpen,
                                icon: const Icon(
                                  Icons.arrow_upward_rounded,
                                  size: 18,
                                ),
                                label: const Text('查看对话'),
                              )
                            else if (voice.phase == AiVoicePhase.error)
                              TextButton(
                                onPressed: voice.dismiss,
                                child: const Text('知道了'),
                              )
                            else
                              SizedBox(
                                height: 40,
                                child: Center(
                                  child: Icon(
                                    cancel
                                        ? Icons.close_rounded
                                        : Icons.mic_rounded,
                                    size: 26,
                                    color: accent,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      );
    },
  );
}

class _RecordingDeadline extends StatelessWidget {
  const _RecordingDeadline({required this.seconds});
  final int seconds;
  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    final color = seconds <= 5
        ? Theme.of(context).colorScheme.error
        : p.primary;
    final time = '00:${seconds.toString().padLeft(2, '0')}';
    return Semantics(
      label: '剩余录音时间 $seconds 秒',
      liveRegion: seconds <= 5,
      child: ExcludeSemantics(
        child: Container(
          key: const Key('ai-voice-deadline'),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: p.surface.withValues(alpha: .9),
            border: Border.all(color: color.withValues(alpha: .18)),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  value: seconds / 30,
                  strokeWidth: 2,
                  strokeCap: StrokeCap.round,
                  color: color,
                  backgroundColor: color.withValues(alpha: .12),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '剩余录音时间',
                  style: TextStyle(fontSize: 12, color: p.muted),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                time,
                style: TextStyle(
                  color: color,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VoiceWavePainter extends CustomPainter {
  const _VoiceWavePainter({
    required this.level,
    required this.color,
    required this.reduce,
  });
  final double level;
  final Color color;
  final bool reduce;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color.withValues(alpha: .85);
    for (var i = 0; i < 19; i++) {
      final shape = math.sin((i + 1) * 1.7).abs() * .55 + .45;
      final envelope = .25 + .75 * math.sin(math.pi * (i + 1) / 20);
      final h = 3 + (reduce ? 4.0 : level * 23) * shape * envelope;
      final x = size.width * (i + .5) / 19;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x, size.height / 2),
            width: 3,
            height: h,
          ),
          const Radius.circular(2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _VoiceWavePainter old) =>
      level != old.level || color != old.color || reduce != old.reduce;
}
