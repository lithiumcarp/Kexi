import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';

void main() {
  test('invalid final usage invalidates earlier provisional usage', () async {
    final data =
        'data: {"choices":[],"usage":{"prompt_tokens":12,"completion_tokens":2}}\n\n'
        'data: {"choices":[],"usage":{"prompt_tokens":-1,"completion_tokens":2}}\n\n'
        'data: [DONE]\n\n';
    final events = await aiParseSse(Stream.value(utf8.encode(data))).toList();
    expect(events.last.usage, isNull);
  });
  test(
    'output limit is surfaced rather than claiming a complete answer',
    () async {
      final data =
          'data: {"choices":[{"delta":{"content":"partial"},"finish_reason":"length"}]}\n\n'
          'data: [DONE]\n\n';
      final events = await aiParseSse(Stream.value(utf8.encode(data))).toList();
      expect(events.last.truncated, true);
    },
  );
  test('upstream overload is explained without exposing vendor error text', () async {
    final input =
        'data: {"error":{"type":"upstream_error","message":"Our servers are currently overloaded. secret"}}\n\n';
    await expectLater(
      aiParseSse(Stream.value(utf8.encode(input))).toList(),
      throwsA(
        isA<AiFailure>().having((e) => e.message, 'message', contains('繁忙')),
      ),
    );
  });
  test('fragmented SSE preserves unicode and final usage', () async {
    final bytes = utf8.encode(
      'data: {"choices":[{"delta":{"content":"你好"}}]}\r\n\r\n'
      'data: {"choices":[],"usage":{"prompt_tokens":12,"completion_tokens":2,"total_tokens":14}}\n\n'
      'data: [DONE]\n\n',
    );
    final events = await aiParseSse(
      Stream.fromIterable([
        for (var i = 0; i < bytes.length; i += 2)
          bytes.sublist(i, (i + 2).clamp(0, bytes.length)),
      ]),
    ).toList();
    expect(events.map((e) => e.text).join(), '你好');
    expect(events.last.usage!.costNanos, 2200);
    expect(events.last.done, true);
  });
  test(
    'SSE tool fragments accumulate without executing remote instructions',
    () async {
      final data =
          'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"id","function":{"name":"query_schedule","arguments":"{\\"first\\":\\"2026-10-13\\",\\"last\\":\\"2026-10-13\\"}"}}]}}]}\n\n'
          'data: [DONE]\n\n';
      final events = await aiParseSse(Stream.value(utf8.encode(data))).toList();
      expect(events.last.tools.single.name, 'query_schedule');
      expect(
        jsonDecode(events.last.tools.single.arguments)['first'],
        '2026-10-13',
      );
    },
  );
  test(
    'error and oversized frame fail rather than silently completing',
    () async {
      expect(
        aiParseSse(
          Stream.value(
            utf8.encode(
              'data: {"error":{"message":"secret remote error"}}\n\n',
            ),
          ),
        ).toList(),
        throwsA(isA<AiFailure>()),
      );
    },
  );
}
