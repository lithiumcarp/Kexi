import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:ruqiclass_p0/ai/ai_chat_text.dart';
import 'package:ruqiclass_p0/ai/ai_ui_widgets.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_ui_policy.dart';
import 'package:ruqiclass_p0/ai/ai_ui_protocol.dart';
import 'package:ruqiclass_p0/ai/ai_answer_blocks.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/domain/models.dart';

const steps =
    '建议先梳理，再练习。\n\n1. 复习概念：整理课本定义。\n2. 做两道例题：检查自己是否理解。\n3. 记录错题：明天再复习。';
const checklist = '出发前检查：\n\n- 教材\n- 笔记本\n- 充好电的电脑';
const explanation = '## 原理\n把复杂任务拆成小任务，逐个完成。\n\n## 例子\n先读一小节，再做一道题，不要只看答案。';

String present(String answer, String request) =>
    aiSupplementScheduleUi(answer, const [], request: request);
List<AiUiBlock> surfaces(String answer) =>
    aiAnswerBlocks(answer).whereType<AiUiBlock>().toList();

class _MarkdownReply extends AiClient {
  int calls = 0;
  @override
  Stream<AiEvent> generate({
    required String key,
    required List<Map<String, dynamic>> messages,
    required AiEffort effort,
    required int maxOutput,
    bool tools = false,
  }) async* {
    calls++;
    yield const AiEvent(text: steps);
    yield const AiEvent(done: true, usage: AiUsage(150, 90));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  test(
    'plain model steps become a native timeline without losing instructions',
    () {
      final out = present(steps, '帮我制定复习步骤');
      final nodes = surfaces(out);
      expect(nodes, hasLength(1));
      expect(nodes.single.node!.type, 'timeline');
      expect(nodes.single.node!.data['items'][1]['title'], '做两道例题：检查自己是否理解。');
      expect(aiUiPlainText(out), contains('明天再复习'));
      expect(out, startsWith('建议先梳理，再练习。'));
    },
  );
  test(
    'checkable task lists work even when the model used ordinary bullets',
    () {
      final node = surfaces(present(checklist, '上课要准备什么')).single.node!;
      expect(node.type, 'checklist');
      expect(node.data['items'].map((e) => e['label']), [
        '教材',
        '笔记本',
        '充好电的电脑',
      ]);
    },
  );
  test(
    'headed explanations become cards with original content exactly once',
    () {
      final out = present(explanation, '讲讲这个方法');
      expect(surfaces(out), hasLength(2));
      final plain = aiUiPlainText(out);
      expect('逐个完成'.allMatches(plain), hasLength(1));
      expect('不要只看答案'.allMatches(plain), hasLength(1));
    },
  );
  test('substantial unheaded explanations become a readable card', () {
    const answer =
        '可以先从最容易完成的一项开始。\n\n把今天必须完成的内容列出来，按优先级排序。每次只专注一个任务，结束后再检查结果。这样可以减少频繁切换任务带来的负担，也更容易看到自己的进展。';
    final out = present(answer, '我总是拖延怎么办');
    expect(surfaces(out).single.node!.type, 'card');
    expect(aiUiPlainText(out), contains('也更容易看到自己的进展'));
  });
  test('substantial one-paragraph explanations get native rich emphasis', () {
    final answer = '先把任务变得具体。${'把**抽象目标**拆成可以检查的小行动，每次完成一项后再继续下一项。' * 4}';
    final out = present(answer, '我总是拖延怎么办');
    final node = surfaces(out).single.node!;
    expect(node.type, 'rich');
    expect(node.summary, '先把任务变得具体。');
    expect(
      node.data['runs'].where((r) => r['style'] == 'accent'),
      hasLength(4),
    );
    expect(aiUiPlainText(out), contains('可以检查的小行动'));
  });
  test(
    'plain preferences, short facts and code are never forcibly decorated',
    () {
      for (final request in ['只用文字列出复习步骤', '不要智能UI', 'plain text only']) {
        expect(present(steps, request), steps);
      }
      for (final source in [
        '你好！',
        '今天是周二。',
        '```dart\n$steps\n```',
        '```unfinished\n$steps',
        '| 项目 | 值 |\n| --- | --- |\n| 课数 | 3 |',
      ]) {
        expect(present(source, '总结一下'), source);
      }
    },
  );
  test(
    'limits keep all original content instead of silently truncating it',
    () {
      final huge = '## 很长的原文\n${'原文内容' * 800}';
      expect(present(huge, '解释一下'), huge);
      final many = List.generate(10, (i) => '- 要点$i').join('\n');
      expect(present(many, '准备清单'), many);
      const nested = '- 第一项\n  - 子项目\n- 第二项';
      expect(present(nested, '准备清单'), nested);
      const checked = '- [x] 教材\n- [ ] 电脑';
      expect(present(checked, '准备清单'), checked);
    },
  );
  test(
    'continuation suffix survives automatic presentation and repeated calls',
    () {
      const marker = '〔回答达到单次长度上限，可继续回答〕';
      final out = present('$steps\n\n$marker', '安排复习步骤');
      expect(surfaces(out), hasLength(1));
      expect(out.endsWith(marker), isTrue);
      expect(present(out, '安排复习步骤'), out);
    },
  );
  for (final dark in [false, true]) {
    testWidgets(
      'auto-presented surfaces fit narrow large-type chat dark=$dark',
      (t) async {
        t.view.physicalSize = const Size(320, 740);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        await t.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              brightness: dark ? Brightness.dark : Brightness.light,
            ),
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      AiChatText(
                        text: present(steps, '复习步骤'),
                        style: const TextStyle(fontSize: 15),
                      ),
                      AiChatText(
                        text: present(checklist, '准备清单'),
                        style: const TextStyle(fontSize: 15),
                      ),
                      AiChatText(
                        text: present(explanation, '解释方法'),
                        style: const TextStyle(fontSize: 15),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.byType(AiUiSurface), findsNWidgets(4));
        expect(find.byType(Scrollable), findsOneWidget);
        expect(t.takeException(), isNull);
        expect(t.binding.hasScheduledFrame, isFalse);
      },
    );
  }
  test(
    'ordinary model reply is stored as UI with one model request',
    () async {
      final repo = await AiRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      final client = _MarkdownReply();
      final ai = AiController(
        openRepository: () async => repo,
        client: client,
        key: 'test',
        deepSeekKey: 'test',
        now: () => DateTime(2026, 10, 27),
      );
      final context = AiScheduleContext(ScheduleSnapshot(), 'default', '合成课表');
      try {
        await ai.load();
        await ai.openContext(context);
        await ai.configure(consent: true);
        await ai.send('帮我制定复习步骤', () => context);
        expect(ai.error, isNull);
        expect(surfaces(ai.messages.last.text).single.node!.type, 'timeline');
        expect(client.calls, 1);
        await ai.openContext(context);
        expect(surfaces(ai.messages.last.text), hasLength(1));
      } finally {
        ai.dispose();
        await Future<void>.delayed(Duration.zero);
      }
    },
  );
}
