import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/ai/ai_page.dart';
import 'package:ruqiclass_p0/ai/ai_quota_panel.dart';
import 'package:ruqiclass_p0/ai/ai_suggestions.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_licenses.dart';

import 'ai_agent_ui_test.dart' show UiAgent;

void main() {
  test('suggestions choose three distinct examples and rotate their set', () {
    expect(aiWelcomePrompts.length, greaterThanOrEqualTo(10));
    final first = aiPickWelcomePrompts(random: Random(3));
    final next = aiPickWelcomePrompts(random: Random(3), previous: first);
    expect(first.length, 3);
    expect(first.toSet().length, 3);
    expect(next.every(first.contains), isFalse);
  });
  testWidgets('AI examples stay stable while controls rebuild', (t) async {
    final ai = UiAgent();
    addTearDown(ai.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: AiPage(
          ai: ai,
          contextProvider: () =>
              AiScheduleContext(ScheduleSnapshot(), 'default', '测试'),
        ),
      ),
    );
    await t.pumpAndSettle();
    final buttons = find.byWidgetPredicate(
      (w) => w is OutlinedButton && w.key.toString().contains('ai-suggestion-'),
    );
    expect(buttons, findsNWidgets(3));
    final keys = t.widgetList(buttons).map((w) => w.key).toList();
    ai.effort = AiEffort.high;
    ai.notifyListeners();
    await t.pumpAndSettle();
    expect(t.widgetList(buttons).map((w) => w.key).toList(), keys);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('consent keeps network disclosure without removed quota copy', (
    t,
  ) async {
    final ai = UiAgent()..consent = false;
    addTearDown(ai.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: AiPage(
          ai: ai,
          contextProvider: () =>
              AiScheduleContext(ScheduleSnapshot(), 'default', '测试'),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('发送给模型', findRichText: true), findsWidgets);
    expect(find.textContaining('保存在本机', findRichText: true), findsWidgets);
    expect(find.textContaining('使用额度', findRichText: true), findsNothing);
    expect(find.textContaining('在本地运行', findRichText: true), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('quota retains percentages and reset clocks without footer', (
    t,
  ) async {
    final ai = UiAgent();
    addTearDown(ai.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AiQuotaPanel(ai: ai)),
      ),
    );
    await t.pump();
    expect(find.byKey(const Key('ai-daily-percent')), findsOneWidget);
    expect(find.byKey(const Key('ai-daily-reset')), findsOneWidget);
    expect(find.byKey(const Key('ai-weekly-reset')), findsOneWidget);
    expect(find.textContaining('共用每日与每周额度'), findsNothing);
    expect(find.text('今日剩余额度'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
  test(
    'all explicit third-party license texts are bundled and readable offline',
    () async {
      for (final source in p2LicenseSources) {
        final text = await rootBundle.loadString(source.asset);
        expect(text.length, greaterThan(500), reason: source.name);
        expect(source.use, isNotEmpty);
      }
    },
  );
  testWidgets('license page lists dependencies and reference notices', (
    t,
  ) async {
    await t.pumpWidget(const MaterialApp(home: P2OpenSourcePage()));
    await t.pumpAndSettle();
    expect(find.text('框架与依赖组件'), findsOneWidget);
    expect(find.text('源流明体 · GenRyu Serif'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
