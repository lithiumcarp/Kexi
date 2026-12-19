import 'package:flutter/material.dart';

import '../domain/shiguang_quote.dart';
import '../p2_store.dart';
import 'ai_context.dart';
import 'ai_page.dart';

String buildAiQuoteExplanationPrompt(ShiguangQuote quote) =>
    '请简洁解释下面句子的含义，并在有把握时补充作者、作品或游戏背景。'
    '不确定的出处或背景请明确说明，不要编造来源或声称已查证。\n\n'
    '原文：\n${quote.text}\n\n出处：${quote.attribution}';

Future<void> openAiQuoteExplanation(
  BuildContext context,
  P2Store store,
  ShiguangQuote quote,
) async {
  final ai = store.ai;
  String? unavailable() {
    if (!ai.ready || store.snapshot == null) {
      return '助手正在准备，请稍后重试。';
    }
    if (!ai.enabled) return '助手已关闭，请先在助手设置中开启。';
    if (ai.busy || ai.configuring) return '请等待当前回答或设置保存完成后再解释。';
    return null;
  }

  void inform(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  final reason = unavailable();
  if (reason != null) {
    inform(reason);
    return;
  }
  AiScheduleContext current() => AiScheduleContext(
    store.snapshot!,
    store.activeTimetableId,
    store.activeTimetableName,
  );
  try {
    await ai.openContext(current());
    if (!context.mounted) return;
    final changed = unavailable();
    if (changed != null) {
      inform(changed);
      return;
    }
    ai.newChat();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AiPage(
          ai: ai,
          contextProvider: current,
          initialPrompt: buildAiQuoteExplanationPrompt(quote),
        ),
      ),
    );
  } catch (_) {
    if (context.mounted) inform('助手暂时无法打开，请稍后重试。');
  }
}
