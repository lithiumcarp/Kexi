import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_quick_prompt.dart';
import 'package:ruqiclass_p0/ai/ai_page.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/domain/models.dart';

class QuickAi extends AiController {
  QuickAi() {
    ready = true;
    consent = true;
  }
  var sends = 0;
  @override
  Future<void> send(String text, AiScheduleContext Function() context) async {
    sends++;
  }
}

void main() {
  for (final send in [true, false]) {
    testWidgets(
      'quick input returns intact draft with send=$send without sending itself',
      (t) async {
        final ai = QuickAi();
        addTearDown(ai.dispose);
        AiQuickRequest? result;
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    result = await showAiQuickPrompt(
                      context: context,
                      ai: ai,
                      timetable: '我的课表',
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('open'));
        await t.pumpAndSettle();
        await t.enterText(find.byKey(const Key('ai-quick-input')), '明天课程在哪里？');
        await t.pumpAndSettle();
        if (send) {
          await t.tap(find.byKey(const Key('ai-quick-send')));
        } else {
          await t.tap(find.byKey(const Key('ai-quick-expand')));
        }
        await t.pumpAndSettle();
        expect(result?.text, '明天课程在哪里？');
        expect(result?.send, send);
        expect(ai.sends, 0);
        expect(find.byKey(const Key('ai-quick-input')), findsNothing);
        await t.pumpWidget(
          MaterialApp(
            home: AiPage(
              ai: ai,
              contextProvider: () =>
                  AiScheduleContext(ScheduleSnapshot(), 'a', '我的课表'),
              initialDraft: result!.text,
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(
          t
              .widget<TextField>(find.byKey(const Key('ai-input')))
              .controller!
              .text,
          result!.text,
        );
        expect(ai.sends, 0);
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets('quick panel remains bounded with keyboard and large text', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final ai = QuickAi();
    addTearDown(ai.dispose);
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.8),
            viewInsets: const EdgeInsets.only(bottom: 310),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAiQuickPrompt(
                context: context,
                ai: ai,
                timetable: '测试课表',
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('ai-quick-input')), findsOneWidget);
    expect(
      t.getBottomRight(find.byKey(const Key('ai-quick-surface'))).dy,
      lessThanOrEqualTo(470),
    );
    expect(t.takeException(), isNull);
  });
}
