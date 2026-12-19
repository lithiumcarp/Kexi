import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_controls.dart';
import 'package:ruqiclass_p0/ai/ai_mode_text.dart';

void main() {
  test('roll goes up, staggers 35ms, and uses a nonlinear landing', () {
    final first = sampleAiModeTextRoll(milliseconds: 120, index: 0);
    final second = sampleAiModeTextRoll(milliseconds: 120, index: 1);
    final third = sampleAiModeTextRoll(milliseconds: 120, index: 2);
    expect(first.y, inExclusiveRange(0, 1));
    expect(first.y, lessThan(second.y));
    expect(second.y, lessThan(third.y));
    expect(first.opacity, greaterThan(second.opacity));
    expect(first.blur, lessThan(second.blur));
    // 80ms into a 400ms enter is already past halfway, not linear motion.
    expect(first.y, lessThan(.5));
    final exit = sampleAiModeTextRoll(
      milliseconds: 120,
      index: 0,
      entering: false,
    );
    expect(exit.y, inExclusiveRange(-1, 0));
    expect(exit.blur, greaterThan(0));
    final landed = sampleAiModeTextRoll(milliseconds: 600, index: 3);
    expect(landed.y, 0);
    expect(landed.opacity, 1);
    expect(landed.blur, 0);
  });

  testWidgets('rapid retargeting keeps latest semantics and stops at rest', (
    t,
  ) async {
    var value = '快速';
    late StateSetter set;
    final semantics = t.ensureSemantics();
    await t.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, change) {
            set = change;
            return Center(
              child: SizedBox(
                width: 200,
                child: AiModeText(
                  value,
                  perCharacter: true,
                  style: const TextStyle(fontSize: 25),
                ),
              ),
            );
          },
        ),
      ),
    );
    for (final text in ['深度思考', '研究', '快速', '深度研究']) {
      set(() => value = text);
      await t.pump();
      await t.pump(const Duration(milliseconds: 45));
      expect(find.bySemanticsLabel(text), findsOneWidget);
      expect(find.byKey(const Key('ai-mode-rolling-paint')), findsOneWidget);
    }
    await t.pumpAndSettle();
    expect(find.text('深度研究'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AiModeText),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
    expect(t.binding.transientCallbackCount, 0);
    expect(t.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('narrow doubled text is masked; reduced motion is immediate', (
    t,
  ) async {
    var value = '轻量思考';
    var reduced = false;
    late StateSetter set;
    await t.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, change) {
            set = change;
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2),
                disableAnimations: reduced,
              ),
              child: Center(
                child: SizedBox(
                  width: 110,
                  child: AiModeText(
                    value,
                    perCharacter: true,
                    style: const TextStyle(fontSize: 25),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    final size = t.getSize(find.byType(AiModeText));
    set(() => value = '深度研究');
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(t.getSize(find.byType(AiModeText)), size);
    expect(t.takeException(), isNull);
    set(() => reduced = true);
    await t.pump();
    expect(find.byKey(const Key('ai-mode-rolling-paint')), findsNothing);
    expect(find.text('深度研究'), findsOneWidget);
    expect(t.binding.transientCallbackCount, 0);
    set(() => value = '快速');
    await t.pump();
    expect(find.text('快速'), findsOneWidget);
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets('selector masks each text row and rolls without closing popup', skip: true, // R12c: superseded by r12c_ai_reasoning_test (per-provider reasoning, unclipped text roll)
 (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAiEffortPicker(
                context: context,
                anchor: const Rect.fromLTWH(100, 520, 48, 48),
                selected: AiEffort.medium,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    for (final key in [
      'ai-strength-label',
      'ai-strength-english',
      'ai-model-name',
    ]) {
      expect(
        find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byType(ClipRect),
        ),
        findsOneWidget,
        reason: '$key needs an independent fixed row mask',
      );
    }
    final titleSize = t.getSize(find.byKey(const Key('ai-strength-label')));
    await t.tap(find.widgetWithText(TextButton, '研究'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 90));
    expect(find.byKey(const Key('ai-mode-rolling-paint')), findsNWidgets(3));
    expect(
      t.getSize(find.byKey(const Key('ai-strength-label'))).height,
      titleSize.height,
    );
    await t.pumpAndSettle();
    expect(find.text('研究'), findsNWidgets(2));
    expect(find.text('GPT 6.1 Sol'), findsOneWidget);
    expect(find.text('模型选择器'), findsOneWidget);
    expect(find.byKey(const Key('ai-mode-rolling-paint')), findsNothing);
    expect(t.binding.transientCallbackCount, 0);
    expect(t.takeException(), isNull);
  });
}
