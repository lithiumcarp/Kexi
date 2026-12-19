import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_page.dart';
import 'package:ruqiclass_p0/ai/ai_quote_explanation.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/shiguang_quote.dart';
import 'package:ruqiclass_p0/p2_my.dart';
import 'package:ruqiclass_p0/p2_quote_history.dart';
import 'package:ruqiclass_p0/p2_store.dart';

const _gameQuote = ShiguangQuote(
  id: 'fixture',
  text: '第一行完整原文。\n第二行也需要保留。',
  source: '角色名（作者）',
  game: '游戏标题',
);

P2Store _store() {
  final store = P2Store();
  store.snapshot = ScheduleSnapshot();
  store.preferences = store.preferences.copyWith(
    quoteId: 'q001',
    quoteHistory: ['q002', 'q001'],
    quoteAppearances: {'q001': 1, 'q002': 1},
    quotesEnabled: false,
  );
  addTearDown(() {
    store.ai.busy = false;
    store.dispose();
  });
  return store;
}

Future<void> _tapExplanation(WidgetTester t) async {
  final button = find.byKey(const Key('quote-ai-explain'));
  await t.scrollUntilVisible(
    button,
    160,
    scrollable: find
        .descendant(
          of: find.byType(P2QuoteDetailPage),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await t.pumpAndSettle();
  await Scrollable.ensureVisible(t.element(button), alignment: .5);
  await t.pumpAndSettle();
  await t.tap(button);
  await t.pumpAndSettle();
}

void main() {
  test('explanation prompt preserves full quote and game attribution', () {
    final prompt = buildAiQuoteExplanationPrompt(_gameQuote);
    expect(prompt, contains('第一行完整原文。\n第二行也需要保留。'));
    expect(prompt, contains('游戏标题 · 角色名（作者）'));
    expect(prompt, contains('不确定'));
    expect(prompt, contains('不要编造'));
  });

  testWidgets('current quote explanation callback receives actual quote', (
    t,
  ) async {
    final store = _store();
    ShiguangQuote? selected;
    await t.pumpWidget(
      MaterialApp(
        home: P2QuoteDetailPage(
          store: store,
          onExplain: (quote) => selected = quote,
        ),
      ),
    );
    await _tapExplanation(t);
    expect(selected, same(store.currentQuote));
    expect(selected?.text, '逝者如斯夫，不舍昼夜。');
    expect(selected?.attribution, '孔子《论语·子罕》');
  });

  testWidgets(
    'history carries explanation callback for the selected sentence',
    (t) async {
      final store = _store();
      ShiguangQuote? selected;
      await t.pumpWidget(
        MaterialApp(
          home: P2QuoteHistoryPage(
            store: store,
            onExplain: (quote) => selected = quote,
          ),
        ),
      );
      final row = find.byKey(const Key('quote-history-q002'));
      await t.scrollUntilVisible(
        row,
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(row);
      await t.pumpAndSettle();
      await _tapExplanation(t);
      expect(selected, same(store.quoteFor('q002')));
      expect(selected?.text, '往者不可谏，来者犹可追。');
    },
  );

  for (final state in ['not ready', 'disabled', 'busy', 'configuring']) {
    testWidgets('helper preserves the existing chat when $state', (t) async {
      final store = _store();
      final ai = store.ai;
      ai.ready = state != 'not ready';
      ai.enabled = state != 'disabled';
      ai.busy = state == 'busy';
      ai.configuring = state == 'configuring';
      ai.chatId = 37;
      ai.messages.add(AiMessage('user', '已有问题'));
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    openAiQuoteExplanation(context, store, _gameQuote),
                child: const Text('解释入口'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('解释入口'));
      await t.pumpAndSettle();
      expect(find.byType(AiPage), findsNothing);
      expect(ai.chatId, 37);
      expect(ai.messages.single.text, '已有问题');
      expect(ai.enabled, state != 'disabled');
      expect(find.byType(SnackBar), findsOneWidget);
    });
  }

  testWidgets(
    'helper opens isolated explanation with visible prompt before consent',
    (t) async {
      final store = _store();
      final ai = store.ai;
      ai.ready = true;
      ai.chatId = 37;
      ai.messages.add(AiMessage('user', '已有问题'));
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    openAiQuoteExplanation(context, store, _gameQuote),
                child: const Text('解释入口'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('解释入口'));
      await t.pumpAndSettle();
      expect(find.byType(AiPage), findsOneWidget);
      expect(ai.chatId, isNull);
      expect(ai.messages, isEmpty);
      expect(ai.timetableId, store.activeTimetableId);
      expect(ai.consent, isFalse);
      expect(ai.busy, isFalse);
      final input = t.widget<TextField>(find.byKey(const Key('ai-input')));
      expect(input.controller!.text, contains('第一行完整原文。\n第二行也需要保留。'));
      expect(input.controller!.text, contains('游戏标题 · 角色名（作者）'));
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'disabled quote settings history retains the default explanation entry',
    (t) async {
      final store = _store();
      await t.pumpWidget(MaterialApp(home: P2QuoteSettingsPage(store: store)));
      final history = find.byKey(const Key('settings-quote-history'));
      await t.scrollUntilVisible(
        history,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(history);
      await t.pumpAndSettle();
      final row = find.byKey(const Key('quote-history-q001'));
      await t.scrollUntilVisible(
        row,
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(row);
      await t.pumpAndSettle();
      await _tapExplanation(t);
      expect(find.text('助手正在准备，请稍后重试。'), findsOneWidget);
      expect(store.preferences.quotesEnabled, isFalse);
    },
  );
}
