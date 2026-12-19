import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_ui_protocol.dart';
import 'package:ruqiclass_p0/ai/ai_ui_widgets.dart';
import 'package:ruqiclass_p0/ai/ai_answer_blocks.dart';
import 'package:ruqiclass_p0/ai/ai_chat_text.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';

final ui267Samples = <Map<String, dynamic>>[
  {
    'type': 'card',
    'title': '复习建议',
    'summary': '建议先复习概念',
    'body': '先梳理概念，再做题。',
    'tag': '学习建议',
  },
  {
    'type': 'metrics',
    'title': '本周概览',
    'summary': '共4节，180分钟',
    'items': [
      {'label': '课程', 'value': '4', 'detail': '已查询范围'},
      {'label': '时长', 'value': '180分钟'},
    ],
  },
  {
    'type': 'timeline',
    'title': '明天安排',
    'summary': '先上数学，再上英语',
    'items': [
      {'label': '08:00–08:50', 'title': '数学', 'detail': 'A101'},
      {'label': '10:00–10:50', 'title': '英语', 'detail': 'A202'},
    ],
  },
  {
    'type': 'bars',
    'title': '建议复习时长',
    'summary': '数学30分钟，英语20分钟',
    'unit': '分钟',
    'items': [
      {'label': '数学', 'value': 30},
      {'label': '英语', 'value': 20},
    ],
  },
  {
    'type': 'table',
    'title': '对比',
    'summary': '两种学习方案',
    'columns': ['方案', '特点'],
    'rows': [
      ['A', '先复习'],
      ['B', '先练习'],
    ],
  },
  {
    'type': 'choices',
    'title': '继续探索',
    'summary': '可进一步细化安排',
    'items': [
      {'label': '细化计划', 'prompt': '请把上面的复习计划细化为具体步骤'},
    ],
  },
];
String ui267Fence(Map<String, dynamic> m) =>
    '```kexi-ui\n${jsonEncode(m)}\n```';

void main() {
  testWidgets('completed surface is retained while later text streams', (
    t,
  ) async {
    Widget host(String tail) => MaterialApp(
      home: Scaffold(
        body: AiChatText(
          text: '${ui267Fence(ui267Samples.first)}\n$tail',
          streaming: true,
          style: const TextStyle(),
        ),
      ),
    );
    await t.pumpWidget(host('后续'));
    final first = t.widget<AiUiSurface>(find.byType(AiUiSurface));
    for (var i = 0; i < 60; i++) {
      await t.pumpWidget(host('后续$i'));
      expect(t.widget<AiUiSurface>(find.byType(AiUiSurface)), same(first));
    }
    await t.pumpAndSettle();
    expect(t.binding.hasScheduledFrame, isFalse);
  });
  test(
    'catalog validates all six surfaces and readable copies have no protocol',
    () {
      for (final sample in ui267Samples) {
        final node = aiParseUiNode(jsonEncode(sample));
        expect(node, isNotNull);
        expect(aiAnswerBlocks(ui267Fence(sample)).single, isA<AiUiBlock>());
        expect(aiUiPlainText(ui267Fence(sample)), contains(sample['title']));
        expect(aiUiPlainText(ui267Fence(sample)), isNot(contains('"type"')));
      }
      expect(
        aiCompletionPreview(ui267Fence(ui267Samples.first)),
        contains('复习建议'),
      );
    },
  );
  test('rejects unsupported, oversized and malformed data', () {
    final invalid = [
      {...ui267Samples.first, 'type': 'webview', 'url': 'javascript:alert(1)'},
      {
        ...ui267Samples[3],
        'items': [
          {'label': 'bad', 'value': -1},
        ],
      },
      {
        ...ui267Samples[3],
        'items': List.filled(9, {'label': 'bad', 'value': 1}),
      },
      {
        ...ui267Samples[4],
        'rows': [
          ['too', 'many', 'cells'],
        ],
      },
      {
        ...ui267Samples[5],
        'items': [
          {'label': 'bad', 'prompt': 7},
        ],
      },
      {...ui267Samples.first, 'body': 'x' * 2401},
    ];
    for (final m in invalid) {
      expect(aiParseUiNode(jsonEncode(m)), isNull);
    }
    expect(aiParseUiNode('[' * 16001), isNull);
    expect(aiParseUiNode('{broken'), isNull);
  });
  test('every stream prefix is safe; complete components render before stream ends', () {
    final source =
        '先看安排。\n${ui267Fence(ui267Samples[2])}\n${ui267Fence(ui267Samples[5])}';
    for (var end = 1; end <= source.length; end++) {
      expect(
        () => aiAnswerBlocks(source.substring(0, end), streaming: true),
        returnsNormally,
      );
    }
    final mid = source.indexOf('```', source.indexOf('A202')) + 3;
    expect(
      aiAnswerBlocks(
        source.substring(0, mid),
        streaming: true,
      ).whereType<AiUiBlock>().first.node,
      isNotNull,
    );
    expect(
      aiAnswerBlocks('```kexi-ui\n{"type":', streaming: true).single,
      isA<AiUiBlock>(),
    );
  });
  testWidgets(
    'invalid UI falls back to readable summary, user text stays literal',
    (t) async {
      final raw = ui267Fence({...ui267Samples.first, 'type': 'unsupported'});
      Widget host(bool user) => MaterialApp(
        home: Scaffold(
          body: AiChatText(text: raw, style: const TextStyle(), user: user),
        ),
      );
      await t.pumpWidget(host(false));
      expect(find.text('建议先复习概念'), findsOneWidget);
      await t.pumpWidget(host(true));
      expect(find.byType(AiUiSurface), findsNothing);
      expect(find.textContaining('"unsupported"'), findsOneWidget);
    },
  );
  for (final dark in [false, true]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('all surfaces fit 320dp dark=$dark textScale=$scale', (
        t,
      ) async {
        t.view.physicalSize = const Size(320, 740);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        String? clicked;
        await t.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              brightness: dark ? Brightness.dark : Brightness.light,
            ),
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: AiChatText(
                    text: ui267Samples.map(ui267Fence).join('\n'),
                    style: const TextStyle(fontSize: 15),
                    onFollowUp: (p) => clicked = p,
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.byType(AiUiSurface), findsNWidgets(6));
        final button = find.byType(OutlinedButton).last;
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        await t.tap(button);
        await t.pump();
        expect(clicked, '请把上面的复习计划细化为具体步骤');
        expect(t.takeException(), isNull);
      });
    }
  }
  testWidgets(
    'streaming stays on one vertical scroller and reduced motion settles',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: SingleChildScrollView(
                child: AiChatText(
                  text: ui267Fence(ui267Samples[2]),
                  streaming: true,
                  style: const TextStyle(fontSize: 15),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(Scrollable), findsOneWidget);
      expect(t.binding.hasScheduledFrame, isFalse);
    },
  );
}
