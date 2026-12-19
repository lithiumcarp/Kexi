import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/domain/models.dart';

class _Interrupted extends AiClient {
  _Interrupted(this.mode);
  final String mode;
  int calls = 0;
  void Function()? stop;
  @override
  Stream<AiEvent> generate({
    required String key,
    required List<Map<String, dynamic>> messages,
    required AiEffort effort,
    required int maxOutput,
    bool tools = false,
  }) async* {
    calls++;
    if (mode == 'unknown') throw const AiFailure('网络超时', retryable: true);
    if (mode == 'rejected') {
      throw const AiFailure('繁忙', retryable: true, requestRejected: true);
    }
    yield const AiEvent(text: '已生成的部分回答');
    yield const AiEvent(usage: AiUsage(1700000, 2500));
    if (mode == 'cancel') stop?.call();
    if (mode == 'error') throw const AiFailure('连接断开', retryable: true);
    if (mode == 'afterDone') {
      yield const AiEvent(done: true, usage: AiUsage(1700000, 2500));
      throw const AiFailure('连接断开');
    }
  }
}

class _DialFailed extends Fake implements HttpClient {
  @override
  Duration? connectionTimeout;
  @override
  Future<HttpClientRequest> postUrl(Uri url) async =>
      throw const SocketException('offline');
  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  test('connection failure before sending is explicitly unbilled', () async {
    await HttpOverrides.runZoned(() async {
      await expectLater(
        AiClient()
            .generate(
              key: 'test',
              messages: const [],
              effort: AiEffort.low,
              maxOutput: 128,
            )
            .toList(),
        throwsA(
          isA<AiFailure>().having((e) => e.requestRejected, 'not sent', true),
        ),
      );
    }, createHttpClient: (_) => _DialFailed());
  });
  test('input reservation uses input rates rather than output rates', () {
    final messages = <Map<String, dynamic>>[
      {'role': 'user', 'content': 'abc'},
    ];
    // 33 serialized UTF8 bytes + 32 message overhead + 512 safety = 577.
    expect(utf8.encode(jsonEncode(messages)).length, 33);
    expect(
      aiReserveNanos(messages, 2048, prices: aiDeepSeekPrices),
      577 * 350 + 2048 * 2000,
    );
  });
  test('valid last SSE frame needs no trailing blank line', () async {
    const source =
        'data: {"choices":[{"delta":{"content":"完成"},"finish_reason":"stop"}]}\n\n'
        'data: {"choices":[],"usage":{"prompt_tokens":2000,"completion_tokens":500}}';
    final events = await aiParseSse(
      Stream.value(utf8.encode(source)),
      prices: aiDeepSeekPrices,
    ).toList();
    expect(events.last.done, isTrue);
    expect(events.last.usage!.costNanos, 1700000);
  });
  for (final mode in [
    'error',
    'eof',
    'cancel',
    'afterDone',
    'unknown',
    'rejected',
  ]) {
    test('interruption accounting: $mode', () async {
      final repo = await AiRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      final client = _Interrupted(mode);
      final now = DateTime.utc(2026, 10, 28, 3);
      final context = AiScheduleContext(ScheduleSnapshot(), 't', '合成课表');
      final ai = AiController(
        openRepository: () async => repo,
        client: client,
        key: 'test',
        deepSeekKey: 'test',
        now: () => now,
        retryDelay: (_) async {},
      );
      client.stop = ai.stop;
      try {
        await ai.load();
        await ai.openContext(context);
        await ai.configure(consent: true);
        await ai.send('测试问题', () => context);
        if (mode == 'rejected') {
          expect(client.calls, 4);
          expect(ai.spent, 0);
          expect(ai.pendingNanos, 0);
        } else if (mode == 'unknown') {
          expect(
            client.calls,
            1,
            reason: 'Unknown accepted work must not multiply hidden spending',
          );
          expect(ai.spent, greaterThan(0));
          expect(ai.pendingNanos, ai.spent);
        } else {
          expect(client.calls, 1);
          expect(
            ai.spent,
            1700000,
            reason: 'A broken stream must not discard reported usage',
          );
          expect(ai.pendingNanos, 0);
          expect(ai.messages.last.text, contains('已生成的部分回答'));
        }
      } finally {
        ai.dispose();
        await Future<void>.delayed(Duration.zero);
      }
    });
  }
}
