import 'dart:convert';

import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_ui_protocol.dart';
import 'package:ruqiclass_p0/ai/ai_answer_blocks.dart';
import 'package:ruqiclass_p0/ai/ai_chat_text.dart';

final ui270Samples = <Map<String, dynamic>>[
  {
    'type': 'rich',
    'title': '先抓住重点',
    'summary': '机会成本是放弃的最佳选择',
    'runs': [
      {'text': '机会成本', 'style': 'accent'},
      {'text': '不是所有代价，', 'style': 'body'},
      {'text': '而是最佳替代方案。', 'style': 'strong'},
      {'text': '注意比较同一时段。', 'style': 'warning'},
    ],
  },
  {
    'type': 'line',
    'title': '复习节奏',
    'summary': '建议逐步增加复习时间',
    'unit': '分钟',
    'items': [
      {'label': '周一', 'value': 10},
      {'label': '周二', 'value': 20},
      {'label': '周三', 'value': 15},
      {'label': '周四', 'value': 30},
    ],
  },
  {
    'type': 'donut',
    'title': '建议时间配比',
    'summary': '数学30，英语20',
    'unit': '分钟',
    'items': [
      {'label': '数学', 'value': 30},
      {'label': '英语', 'value': 20},
    ],
  },
  {
    'type': 'checklist',
    'title': '今天的准备',
    'summary': '逐项检查出门准备',
    'items': [
      {'label': '带上教材', 'detail': '确认课程所需材料'},
      {'label': '检查教室'},
    ],
  },
  {
    'type': 'tabs',
    'title': '两种思路',
    'summary': '可切换查看不同方案',
    'items': [
      {'label': '先理解', 'body': '**先理解概念**，再做题。'},
      {'label': '先练习', 'body': '先做题，找到薄弱点。'},
    ],
  },
];
String ui270Fence(Map<String, dynamic> m) =>
    '```kexi-ui\n${jsonEncode(m)}\n```';
void main() {
  testWidgets(
    'local checklist retains streamed state and never sends followup',
    (t) async {
      var calls = 0;
      void ask(String _) {
        calls++;
      }

      Widget host(String tail) => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AiChatText(
              text: '${ui270Fence(ui270Samples[3])}\n$tail',
              streaming: true,
              style: const TextStyle(fontSize: 15),
              onFollowUp: ask,
            ),
          ),
        ),
      );
      await t.pumpWidget(host('后续'));
      await t.pumpAndSettle();
      await t.tap(find.text('带上教材'));
      await t.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);
      await t.pumpWidget(host('后续更多文字'));
      await t.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);
      expect(calls, 0);
      expect(find.byType(Scrollable), findsOneWidget);
      expect(t.binding.hasScheduledFrame, isFalse);
    },
  );
  test('new native catalog validates and exports readable content', () {
    for (final sample in ui270Samples) {
      final node = aiParseUiNode(jsonEncode(sample));
      expect(node, isNotNull, reason: sample['type'] as String);
      expect(aiAnswerBlocks(ui270Fence(sample)).single, isA<AiUiBlock>());
      expect(aiUiPlainText(ui270Fence(sample)), contains(sample['title']));
    }
    final rich = aiParseUiNode(jsonEncode(ui270Samples.first))!;
    expect(rich.plainText, contains('不是所有代价'));
    expect(rich.plainText, isNot(contains('accent')));
  });
  test(
    'rejects unsafe style, nonfinite numbers and oversized interaction fields',
    () {
      final invalid = [
        {
          ...ui270Samples.first,
          'runs': [
            {'text': 'x', 'style': 'javascript'},
          ],
        },
        {
          ...ui270Samples.first,
          'runs': List.filled(13, {'text': 'x', 'style': 'body'}),
        },
        {
          ...ui270Samples[2],
          'items': [
            {'label': 'negative', 'value': -2},
          ],
        },
        {
          ...ui270Samples[3],
          'items': [
            {'label': 'x', 'detail': 3},
          ],
        },
        {
          ...ui270Samples[4],
          'items': List.filled(5, {'label': 'x', 'body': 'text'}),
        },
        {
          ...ui270Samples[4],
          'items': [
            {'label': 'x', 'body': 'a' * 1601},
          ],
        },
      ];
      for (final sample in invalid) {
        expect(aiParseUiNode(jsonEncode(sample)), isNull);
      }
      final negative = {
        ...ui270Samples[1],
        'items': [
          {'label': '变化', 'value': -20},
        ],
      };
      expect(aiParseUiNode(jsonEncode(negative)), isNotNull);
      final zero = {
        ...ui270Samples[2],
        'items': [
          {'label': '暂无', 'value': 0},
        ],
      };
      expect(aiParseUiNode(jsonEncode(zero)), isNotNull);
    },
  );
  test(
    'all new streaming prefixes remain safe and completed nodes survive',
    () {
      final content = ui270Samples.map(ui270Fence).join('\n');
      for (var end = 1; end <= content.length; end++) {
        expect(
          () => aiAnswerBlocks(content.substring(0, end), streaming: true),
          returnsNormally,
        );
      }
      expect(aiAnswerBlocks(content).whereType<AiUiBlock>().length, 5);
    },
  );
}
