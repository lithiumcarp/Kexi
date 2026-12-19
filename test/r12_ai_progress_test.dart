import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_ui_progress.dart';
import 'package:ruqiclass_p0/ai/ai_ui_protocol.dart';

void main() {
  test('progress parses ring/bar, clamps value, rejects bad style', () {
    final n = aiParseUiNode(
      '{"type":"progress","title":"t","summary":"s","style":"ring",'
      '"items":[{"label":"数学","value":120},{"label":"英语","value":3,"max":5}]}',
    )!;
    expect((n.data['items'] as List).first['value'], 100);
    expect(aiParseUiNode('{"type":"progress","title":"t","summary":"s",'
        '"style":"pie","items":[{"label":"a","value":1}]}'), isNull);
  });

  testWidgets('rings and bars render and settle', (tester) async {
    for (final style in ['ring', 'bar']) {
      final node = aiParseUiNode(
        '{"type":"progress","title":"t","summary":"s","style":"$style",'
        '"items":[{"label":"数学","value":60},{"label":"英语","value":3,"max":5}]}',
      )!;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: AiUiProgress(key: ValueKey(style), node: node)),
      ));
      await tester.pumpAndSettle();
      expect(find.text('数学'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
