import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';

void main() {
  test('built-in model settings map three UI strengths and rates', () {
    const sol = AiConnection.builtIn(AiBuiltInModel.sol);
    const deepSeek = AiConnection.builtIn(AiBuiltInModel.deepseek);

    expect(sol.model, 'gpt-6.1-sol');
    expect(sol.url.toString(), 'https://ai-pixel.online/v1/chat/completions');
    expect(deepSeek.model, 'deepseek-v4-flash-0731');
    expect(
      deepSeek.url.toString(),
      'https://discovery-api.intern-ai.org.cn/v1/chat/completions',
    );
    expect(AiEffort.values.map((e) => e.label), ['快速', '思考', '深度']);
    expect(AiEffort.values.map(deepSeek.effortFor), ['low', 'high', 'max']);
    expect(deepSeek.effortFor(AiEffort.low), 'low');
    expect(deepSeek.prices.input, 350);
    expect(deepSeek.prices.output, 2000);
    expect(deepSeek.prices.cached, 20);
    final deepSeekUsage = AiUsage.fromJson({
      'prompt_tokens': 1000,
      'completion_tokens': 10,
      'total_tokens': 1010,
      'prompt_tokens_details': {
        'cached_tokens': 100,
        'created_cache_tokens': 50,
      },
    }, prices: deepSeek.prices)!;
    expect(deepSeekUsage.costNanos, 337000);
    expect(deepSeekUsage.tokens, 1010);
    expect(aiBudgetNanos, 250000000);
    expect(aiWeeklyBudgetNanos, 1100000000);
  });
}
