import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/ai/ai_page.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_liquid_glass.dart';
import 'package:ruqiclass_p0/ai/ai_chat_text.dart';

void main() {
  sqfliteFfiInit();
  testWidgets(
    'five presets stay with composer; narrow large text and keyboard remain usable',
    (t) async {
      t.view.physicalSize = const Size(320, 740);
      t.view.devicePixelRatio = 1;
      t.view.viewInsets = const FakeViewPadding(bottom: 220);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetViewInsets);
      late AiController ai;
      final context = AiScheduleContext(ScheduleSnapshot(), 'first', '我的课表');
      await t.runAsync(() async {
        final repo = await AiRepository.open(
          path: inMemoryDatabasePath,
          factory: databaseFactoryFfi,
        );
        ai = AiController(openRepository: () async => repo, key: 'test-only');
        await ai.load();
        await ai.configure(consent: true);
        await ai.openContext(context);
        ai.messages.add(
          AiMessage(
            'assistant',
            List.generate(20, (i) => '测试回答 $i').join('\n'),
          ),
        );
      });
      await t.pumpWidget(
        MaterialApp(
          builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(ctx)
                .copyWith(textScaler: const TextScaler.linear(1.8)),
            child: child!,
          ),
          home: AiPage(ai: ai, contextProvider: () => context),
        ),
      );
      expect(find.byTooltip('模型选择器：轻量思考'), findsOneWidget);
      expect(find.byTooltip('查看今日额度'), findsOneWidget);
      await t.tap(find.byTooltip('模型选择器：轻量思考'));
      await t.pumpAndSettle();
      expect(find.text('DeepSeek V4'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      await t.tap(find.widgetWithText(TextButton, '深度思考'));
      await t.pumpAndSettle();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await t.pumpAndSettle();
      expect(ai.effort, AiEffort.high);
      expect(find.byTooltip('模型选择器：深度思考'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('查看今日额度'));
      await t.pumpAndSettle();
      expect(find.text('今日额度'), findsOneWidget);
      t.view.physicalSize = const Size(740, 360);
      t.view.viewInsets = const FakeViewPadding(bottom: 110);
      await t.pumpAndSettle();
      final panel = t.getRect(
        find
            .ancestor(
              of: find.text('今日额度'),
              matching: find.byType(P2LiquidGlass),
            )
            .last,
      );
      expect(panel.top, greaterThanOrEqualTo(0));
      expect(panel.right, lessThanOrEqualTo(740));
      expect(panel.bottom, lessThanOrEqualTo(250));
      t.view.physicalSize = const Size(320, 740);
      t.view.viewInsets = const FakeViewPadding(bottom: 220);
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      final input = t.getRect(find.byKey(const Key('ai-input')));
      expect(input.bottom, lessThan(520));
      final list = t.getRect(find.byKey(const Key('ai-chat-scroll')));
      final composer = t.getRect(find.byKey(const Key('ai-composer-glass')));
      final outsideViewport = find.ancestor(
        of: find.byKey(const Key('ai-composer-glass')),
        matching: find.byType(SingleChildScrollView),
      );
      expect(
        outsideViewport,
        findsNothing,
        reason: 'The glass backdrop must remain outside the input content viewport.',
      );
      expect(list.bottom, greaterThan(composer.top));
      final scroll = t
          .widget<ListView>(find.byKey(const Key('ai-chat-scroll')))
          .controller!;
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const Key('ai-input')),
        '第一行\n第二行\n第三行\n第四行',
      );
      await t.pumpAndSettle();
      expect(
        t.getRect(find.byType(AiChatText).last).bottom,
        lessThan(t.getRect(find.byKey(const Key('ai-composer-glass'))).top),
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(() async {
        ai.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
    },
  );
}
