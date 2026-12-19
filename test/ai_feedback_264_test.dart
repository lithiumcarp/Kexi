import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_completion_banner.dart';
import 'package:ruqiclass_p0/ai/ai_orb.dart';
import 'package:ruqiclass_p0/ai/ai_voice_controller.dart';
import 'package:ruqiclass_p0/ai/ai_voice_overlay.dart';

import 'ai_254_ui_test.dart' show BannerAi, resume;
import 'ai_voice_263_test.dart' show FakeCapture, FakeTransport;

void main() {
  testWidgets('banner clearly identifies an answer completion', (t) async {
    resume(t);
    final ai = BannerAi();
    await t.pumpWidget(
      MaterialApp(
        builder: (_, child) =>
            AiCompletionHost(ai: ai, onOpen: (_) async {}, child: child!),
        home: const Scaffold(),
      ),
    );
    ai.complete(1);
    await t.pump();
    await t.pumpAndSettle();
    expect(find.text('回答已完成'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    ai.dispose();
  });

  testWidgets('remaining recording deadline is visible from the first second', (
    t,
  ) async {
    final capture = FakeCapture(), transport = FakeTransport();
    final voice = AiVoiceController(
      capture: capture,
      transportFactory: () => transport,
      loadKey: () async => 'test',
      onSubmit: (_, _) async {},
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [AiVoiceOverlay(voice: voice, onOpen: () {})],
          ),
        ),
      ),
    );
    await t.runAsync(voice.begin);
    await t.pumpAndSettle();
    expect(find.text('00:30'), findsOneWidget);
    expect(find.text('剩余录音时间'), findsOneWidget);
    await t.runAsync(voice.cancel);
    await t.pumpWidget(const SizedBox.shrink());
    voice.dispose();
  });

  testWidgets('orb updates when request enters thinking and generating', (
    t,
  ) async {
    final ai = BannerAi();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiOrb(ai: ai, onOpen: () {}),
        ),
      ),
    );
    ai.busy = true;
    ai.phase = '正在思考';
    ai.pulse();
    await t.pump();
    expect(find.byKey(const Key('ai-orb-status')), findsOneWidget);
    expect(find.byIcon(Icons.psychology_alt_rounded), findsOneWidget);
    ai.phase = '正在生成回答';
    ai.pulse();
    await t.pump(const Duration(milliseconds: 250));
    expect(find.byIcon(Icons.edit_note_rounded), findsOneWidget);
    ai.busy = false;
    await t.pumpWidget(const SizedBox.shrink());
    ai.dispose();
  });
}
