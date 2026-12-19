import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_connection.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';
void main() {
  test('custom URL normalization rejects credentials and insecure destinations', () {
    expect(AiConnection.custom(endpoint:'https://example.test/v1/', model:'model').url.path, '/v1/chat/completions');
    expect(AiConnection.custom(endpoint:'https://example.test/v1/chat/completions', model:'model').url.path, '/v1/chat/completions');
    for (final endpoint in ['http://example.test','https://key@example.test','https://example.test?key=secret','https://example.test/#x']) {
      expect(() => AiConnection.custom(endpoint:endpoint, model:'model'), throwsArgumentError);
    }
  });
  test('daily cap and personal prices reserve conservatively', () {
    expect(aiBudgetNanos, 250000000);
    final rates = AiPrices.fromDollars(input:2, output:8, cached:.2);
    expect(AiUsage.fromJson({'prompt_tokens':100,'completion_tokens':10}, prices:rates)!.costNanos, 280000);
    expect(aiReserveNanos([{'role':'user','content':'test'}],256,prices:rates),
      greaterThan(aiReserveNanos([{'role':'user','content':'test'}],256)));
  });
}
