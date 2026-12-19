import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';

void main() {
  test(
    'malformed field shapes fail as nonretryable protocol failures',
    () async {
      for (final json in [
        '{"choices":{}}',
        '{"choices":[{"delta":{"tool_calls":{}}}]}',
        '{"choices":[{"delta":{"tool_calls":[{"index":0,"id":12}]}}]}',
      ]) {
        await expectLater(
          aiParseSse(Stream.value(utf8.encode('data: $json\n\n'))).toList(),
          throwsA(
            isA<AiFailure>().having((e) => e.retryable, 'retryable', false),
          ),
        );
      }
    },
  );
  test('thinking signals are emitted without revealing chain text; busy is retryable', () async {
    const s =
        'data: {"choices":[{"delta":{"reasoning_content":"private internal reasoning"}}]}\n\n'
        'data: {"choices":[{"delta":{"content":"answer"}}]}\n\n'
        'data: [DONE]\n\n';
    final e = await aiParseSse(Stream.value(utf8.encode(s))).toList();
    expect(e.first.stage, 'thinking');
    expect(e.map((x) => x.text).join(), 'answer');
    expect(e.last.toolReasoning, 'private internal reasoning');
    await expectLater(
      aiParseSse(
        Stream.value(
          utf8.encode(
            'data: {"error":{"type":"upstream_error","message":"secret vendor"}}\n\n',
          ),
        ),
      ).toList(),
      throwsA(isA<AiFailure>().having((x) => x.retryable, 'retryable', true)),
    );
  });
}
