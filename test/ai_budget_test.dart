import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';

void main() {
  test(
    'usage counts cached input once and output including reported reasoning',
    () {
      final u = AiUsage.fromJson({
        'prompt_tokens': 1000,
        'completion_tokens': 100,
        'total_tokens': 1100,
        'prompt_tokens_details': {'cached_tokens': 200},
        'completion_tokens_details': {'reasoning_tokens': 80},
      })!;
      expect(u.costNanos, 132000); // 800*100 + 200*10 + 100*500
    },
  );
  test(
    'missing detailed counts uses highest price and malformed usage is unknown',
    () {
      expect(AiUsage.fromJson({'total_tokens': 1000})!.costNanos, 500000);
      expect(
        AiUsage.fromJson({'prompt_tokens': -1, 'completion_tokens': 2}),
        isNull,
      );
      expect(AiUsage.fromJson({}), isNull);
    },
  );
  test('cache creation is conservative additional input cost and total discrepancy covered', () {
    expect(
      AiUsage.fromJson({
        'prompt_tokens': 1000,
        'completion_tokens': 0,
        'total_tokens': 1100,
        'cache_creation_input_tokens': 100,
      })!.costNanos,
      greaterThanOrEqualTo(162500),
    );
  });
  test('reservation is conservative, capped and counts UTF8 plus output', () {
    expect(
      aiReserveNanos([
        {'role': 'user', 'content': '你好'},
      ], 256),
      greaterThan(256 * 500),
    );
    expect(aiBudgetNanos, 250000000);
  });
  test('Beijing day uses absolute instant regardless host timezone', () {
    expect(aiDay(DateTime.utc(2026, 10, 12, 15, 59)), '2026-10-12');
    expect(aiDay(DateTime.utc(2026, 10, 12, 16)), '2026-10-13');
  });
}
