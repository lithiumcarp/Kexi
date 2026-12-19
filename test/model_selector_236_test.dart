import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_controls.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';

void main() {
  testWidgets(
    'model picker persists effort on release and stays open until dismissed',
    (t) async {
      AiEffort? result;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                child: const Text('open'),
                onPressed: () async {
                  await showAiEffortPicker(
                    context: c,
                    anchor: const Rect.fromLTWH(100, 520, 48, 48),
                    selected: AiEffort.medium,
                    onEffortChanged: (value) async => result = value,
                  );
                },
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      expect(find.text('模型选择器'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      final slider = t.widget<Slider>(find.byType(Slider));
      expect(slider.divisions, 4);
      expect(slider.value, 1);
      final track = t.getRect(find.byType(Slider));
      final g = await t.startGesture(Offset(track.center.dx, track.center.dy));
      await g.moveTo(Offset(track.right - 20, track.center.dy));
      await t.pump();
      expect(result, isNull);
      expect(t.widget<Slider>(find.byType(Slider)).value, 4);
      await g.up();
      await t.pumpAndSettle();
      expect(result, AiEffort.high);
      expect(find.text('模型选择器'), findsOneWidget);
      expect(find.text('High'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('模型选择器'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}
