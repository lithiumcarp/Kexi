import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_controls.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';

void main() {
  testWidgets(
    'built-in selector has five combined presets without a model list',
    (t) async {
      AiBuiltInModel? switchedTo;
      AiEffort? result;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () async {
                  await showAiEffortPicker(
                    context: c,
                    anchor: const Rect.fromLTWH(100, 520, 48, 48),
                    selected: AiEffort.medium,
                    connection: const AiConnection.builtIn(AiBuiltInModel.sol),
                    onEffortChanged: (value) async => result = value,
                    onModelChanged: (model) async => switchedTo = model,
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
      expect(find.text('GPT 6.1 Sol'), findsWidgets);
      expect(t.widget<Slider>(find.byType(Slider)).divisions, 4);
      expect(t.widget<Slider>(find.byType(Slider)).value, 3);
      expect(find.byKey(const Key('ai-model-option')), findsNothing);
      await t.tap(find.widgetWithText(TextButton, '深度思考'));
      await t.pumpAndSettle();
      expect(switchedTo, AiBuiltInModel.deepseek);
      expect(find.text('DeepSeek V4'), findsOneWidget);
      expect(t.widget<Slider>(find.byType(Slider)).value, 2);
      expect(find.text('Max'), findsOneWidget);
      expect(find.text('关闭思考'), findsNothing);
      final track = t.getRect(find.byType(Slider));
      final gesture = await t.startGesture(
        Offset(track.center.dx, track.center.dy),
      );
      await gesture.moveTo(Offset(track.right - 20, track.center.dy));
      await t.pump();
      expect(result, AiEffort.high);
      await gesture.up();
      await t.pumpAndSettle();
      expect(result, AiEffort.high);
      expect(find.text('High'), findsOneWidget);
      expect(switchedTo, AiBuiltInModel.sol);
      expect(find.text('模型选择器'), findsOneWidget);
    },
  );
}
