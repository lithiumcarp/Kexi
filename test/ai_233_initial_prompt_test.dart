import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_page.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/domain/models.dart';

class InitialAi extends AiController {
  final sent = <String>[];
  @override
  Future<List<Map<String, Object?>>> history() async => [];
  @override
  Future<void> configure({
    bool? consent,
    bool? enabled,
    bool? readSchedule,
    bool? right,
    double? orbFraction,
    AiOrbLongPressAction? orbLongPressAction,
    AiEffort? effort,
  }) async {
    if (consent != null) this.consent = consent;
    notifyListeners();
  }

  @override
  Future<void> send(String text, AiScheduleContext Function() context) async {
    sent.add(text);
    notifyListeners();
  }
}

void main() {
  for (final consent in [false, true]) {
    testWidgets(
      'quote prompt sends once after consent=$consent and stays isolated from rebuilds',
      (t) async {
        t.view.physicalSize = const Size(390, 844);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final ai = InitialAi()
          ..ready = true
          ..consent = consent;
        final context = AiScheduleContext(ScheduleSnapshot(), 't', '测试');
        const prompt = '解释原文：测试句子。出处：测试作者《测试作品》';
        await t.pumpWidget(
          MaterialApp(
            home: AiPage(
              ai: ai,
              contextProvider: () => context,
              initialPrompt: prompt,
            ),
          ),
        );
        await t.pumpAndSettle();
        if (!consent) {
          expect(ai.sent, isEmpty);
          await t.ensureVisible(find.text('同意并开始使用'));
          await t.tap(find.text('同意并开始使用'));
          await t.pumpAndSettle();
        }
        expect(ai.sent, [prompt]);
        ai.notifyListeners();
        await t.pumpAndSettle();
        expect(ai.sent, [prompt]);
        await t.pumpWidget(const SizedBox());
        ai.dispose();
      },
    );
  }
  testWidgets('history navigation cancels deferred quote send before consent', (
    t,
  ) async {
    final ai = InitialAi()
      ..ready = true
      ..consent = false;
    final context = AiScheduleContext(ScheduleSnapshot(), 't', '测试');
    await t.pumpWidget(
      MaterialApp(
        home: AiPage(
          ai: ai,
          contextProvider: () => context,
          initialPrompt: '待解释句子及出处',
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('聊天记录'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('同意并开始使用'));
    await t.tap(find.text('同意并开始使用'));
    await t.pumpAndSettle();
    expect(ai.sent, isEmpty);
    await t.pumpWidget(const SizedBox());
    ai.dispose();
  });
}
