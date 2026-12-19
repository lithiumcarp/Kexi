import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_completion_banner.dart';
import 'package:ruqiclass_p0/p2_top_notice.dart';
import 'package:ruqiclass_p0/ai/ai_page.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/ai/ai_chat_text.dart';
import 'package:ruqiclass_p0/ai/ai_time.dart';
import 'package:ruqiclass_p0/ai/ai_answer_blocks.dart';
import 'package:ruqiclass_p0/domain/models.dart';

class BannerAi extends AiController {
  int stops = 0;
  BannerAi() {
    ready = consent = true;
  }
  void complete(int id) {
    this.completion = AiCompletion(id, id, 'test', '我的课表');
    busy = false;
    notifyListeners();
  }

  void pulse() => notifyListeners();
  @override
  void stop() {
    stops++;
    super.stop();
  }
}

void pause(WidgetTester t) {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    t.binding.handleAppLifecycleStateChanged(state);
  }
}

void resume(WidgetTester t) {
  if (t.binding.lifecycleState == AppLifecycleState.paused) {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  }
  if (t.binding.lifecycleState == AppLifecycleState.hidden) {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  }
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
}

void main() {
  testWidgets(
    'banner only once, dismiss/open, narrow large text, no page dim',
    (t) async {
      t.view.physicalSize = const Size(320, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      resume(t);
      final ai = BannerAi();
      var opened = 0, behind = 0;
      await t.pumpWidget(
        MaterialApp(
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c)
                .copyWith(textScaler: const TextScaler.linear(1.8)),
            child: AiCompletionHost(
              ai: ai,
              onOpen: (_) async {
                opened++;
              },
              child: child!,
            ),
          ),
          home: Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => behind++,
                child: const Text('下方页面'),
              ),
            ),
          ),
        ),
      );
      final barriersBefore = find.byType(ModalBarrier).evaluate().length;
      ai.complete(1);
      await t.pump();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('ai-completion-banner')), findsOneWidget);
      expect(find.byType(ModalBarrier).evaluate().length, barriersBefore);
      await t.tap(find.text('下方页面'));
      await t.pump();
      expect(behind, 1);
      expect(find.byIcon(Icons.close_rounded), findsNothing);
      await t.drag(
        find.byKey(const Key('ai-completion-banner')),
        const Offset(0, -68),
      );
      await t.pumpAndSettle();
      ai.pulse();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('ai-completion-banner')), findsNothing);
      ai.complete(2);
      await t.pump();
      await t.pumpAndSettle();
      await t.tap(find.text('回答已完成'));
      await t.pumpAndSettle();
      expect(opened, 1);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      ai.dispose();
    },
  );
  testWidgets(
    'active chat suppresses banner; closing or backgrounding chat never stops request',
    (t) async {
      resume(t);
      final ai = BannerAi()..busy = true;
      await t.pumpWidget(
        MaterialApp(
          home: AiPage(
            ai: ai,
            contextProvider: () =>
                AiScheduleContext(ScheduleSnapshot(), 'test', '课表'),
          ),
        ),
      );
      expect(ai.viewing, isTrue);
      pause(t);
      await t.pump();
      expect(ai.stops, 0);
      resume(t);
      await t.pump();
      await t.pumpWidget(const SizedBox());
      expect(ai.stops, 0);
      expect(ai.viewing, isFalse);
      ai.busy = false;
      ai.dispose();
    },
  );
  testWidgets('AI queues above a held tip and waits for its exit', (t) async {
    resume(t);
    final ai = BannerAi();
    const tipKey = Key('tip-fixture');
    final tips = ValueNotifier<P2Notice?>(
      const P2Notice(
        key: tipKey,
        icon: Icons.notifications_outlined,
        title: '示例提示',
        description: '示例说明',
        lifetime: Duration(seconds: 6),
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        builder: (_, child) => AiCompletionHost(
          ai: ai,
          tips: tips,
          onOpen: (_) async {},
          child: child!,
        ),
        home: const Scaffold(),
      ),
    );
    await t.pumpAndSettle();
    final tip = find.byKey(tipKey);
    final reply = find.byKey(const Key('ai-completion-banner'));
    final touch = await t.startGesture(t.getCenter(tip));
    ai.complete(1);
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(tip, findsOneWidget);
    expect(reply, findsNothing);
    await touch.up();
    await t.pumpAndSettle();
    expect(tip, findsNothing);
    expect(reply, findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    tips.dispose();
    ai.dispose();
  });
  testWidgets(
    'completion while background waits until resume; viewed answers never banner',
    (t) async {
      resume(t);
      final ai = BannerAi();
      await t.pumpWidget(
        MaterialApp(
          builder: (c, child) =>
              AiCompletionHost(ai: ai, onOpen: (_) async {}, child: child!),
          home: const Scaffold(),
        ),
      );
      ai.attachView();
      ai.complete(1);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('ai-completion-banner')), findsNothing);
      ai.detachView();
      pause(t);
      ai.complete(2);
      await t.pump();
      expect(find.byKey(const Key('ai-completion-banner')), findsNothing);
      resume(t);
      await t.pump();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('ai-completion-banner')), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      ai.dispose();
    },
  );
  test('parser preserves escaped pipes, code, incomplete rows, and date includes minutes', () {
    final blocks = aiAnswerBlocks(
      '| 项目 | 说明 |\n| --- | --- |\n| A\\|B | `x|y` |\n| 未完成\n```dart\nprint(1);',
    );
    final table = blocks.first as AiTableBlock;
    expect(table.rows.last, ['A|B', '`x|y`']);
    expect((blocks[1] as AiTextBlock).text, contains('未完成'));
    expect((blocks.last as AiCodeBlock).text, 'print(1);');
    expect(aiDateTime(DateTime(2026, 10, 19, 8, 3)), '2026/10/19 08:03');
  });
  testWidgets(
    'streamed mixed formatting supports large text without vertical sub-scroll',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
              child: SizedBox(
                width: 280,
                child: ListView(
                  children: const [
                    AiChatText(
                      text: '# 安排\n\n> 别忘记预习\n\n| 时间 | 课程 |\n| --- | --- |\n| 09:00 | **数学** |\n```dart\nprint("安全内容");\n```',
                      style: TextStyle(fontSize: 15),
                      streaming: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(Table), findsOneWidget);
      for (final view in t.widgetList<SingleChildScrollView>(
        find.byType(SingleChildScrollView),
      )) {
        expect(view.scrollDirection, Axis.horizontal);
      }
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );
}
