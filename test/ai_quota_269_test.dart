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

const _completed =
    'data: {"choices":[{"delta":{"content":"机会成本是放弃的最佳替代方案的价值。"},"finish_reason":"stop"}]}\n\n'
    'data: {"choices":[],"usage":{"prompt_tokens":2000,"completion_tokens":500,"total_tokens":2500}}\n\n';

class _Headers extends Fake implements HttpHeaders {
  @override
  ContentType? contentType;
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  _Response(this.statusCode, this.body);
  @override
  final int statusCode;
  final String body;
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream.value(utf8.encode(body)).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Request extends Fake implements HttpClientRequest {
  _Request(this.response);
  final _Response response;
  @override
  bool followRedirects = true;
  @override
  final HttpHeaders headers = _Headers();
  @override
  void write(Object? object) {}
  @override
  Future<HttpClientResponse> close() async => response;
}

class _Client extends Fake implements HttpClient {
  _Client(this.next);
  final _Response Function() next;
  @override
  Duration? connectionTimeout;
  @override
  Future<HttpClientRequest> postUrl(Uri url) async => _Request(next());
  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  test(
    'complete SSE with usage settles even when gateway omits DONE',
    () async {
      final events = await aiParseSse(
        Stream.value(utf8.encode(_completed)),
        prices: aiDeepSeekPrices,
      ).toList();
      expect(events.last.done, isTrue);
      expect(events.last.usage!.costNanos, 1700000);
    },
  );
  test(
    'EOF without terminal finish remains an unknown interrupted stream',
    () async {
      const s = 'data: {"choices":[{"delta":{"content":"半句话"}}]}\n\n';
      await expectLater(
        aiParseSse(Stream.value(utf8.encode(s))).toList(),
        throwsA(isA<AiFailure>()),
      );
    },
  );
  test(
    'terminal finish cannot hide a truncated trailing usage frame',
    () async {
      final s = '${_completed}data: {"usage":';
      await expectLater(
        aiParseSse(Stream.value(utf8.encode(s))).toList(),
        throwsA(isA<AiFailure>()),
      );
    },
  );
  test(
    'length finish without DONE retains truncation and reported usage',
    () async {
      final events = await aiParseSse(
        Stream.value(
          utf8.encode(_completed.replaceFirst('"stop"', '"length"')),
        ),
        prices: aiDeepSeekPrices,
      ).toList();
      expect(events.last.truncated, isTrue);
      expect(events.last.usage!.costNanos, 1700000);
    },
  );
  for (final status in [429, 503]) {
    test(
      'HTTP $status retry accounting distinguishes rejection from unknown work',
      () async {
        final repo = await AiRepository.open(
          path: inMemoryDatabasePath,
          factory: databaseFactoryFfi,
        );
        final now = DateTime.utc(2026, 10, 24, 3);
        final context = AiScheduleContext(ScheduleSnapshot(), 't', '合成课表');
        final ai = AiController(
          openRepository: () async => repo,
          client: AiClient(),
          key: 'unused-test',
          deepSeekKey: 'unused-test',
          now: () => now,
          retryDelay: (_) async {},
        );
        var calls = 0;
        try {
          await ai.load();
          await ai.openContext(context);
          await ai.configure(consent: true);
          await HttpOverrides.runZoned(
            () async {
              await ai.send('什么是机会成本？', () => context);
            },
            createHttpClient: (_) => _Client(() {
              calls++;
              return calls <= 3
                  ? _Response(status, '{}')
                  : _Response(
                      200,
                      status == 429
                          ? _completed
                          : '${_completed}data: [DONE]\n\n',
                    );
            }),
          );
          if (status == 429) {
            expect(calls, 4);
            expect(ai.error, isNull);
            expect(
              ai.pendingNanos,
              0,
              reason: 'Rejected retries cannot consume the local quota',
            );
            expect(ai.spent, 1700000);
          } else {
            expect(calls, 1);
            expect(ai.error, contains('避免重复消耗'));
            expect(
              ai.pendingNanos,
              greaterThan(0),
              reason: '5xx may follow billed upstream work',
            );
            expect(ai.spent, ai.pendingNanos);
          }
        } finally {
          ai.dispose();
          await Future<void>.delayed(Duration.zero);
        }
      },
    );
  }
  test(
    'four explicit busy rejections exhaust retries with no consumed quota',
    () async {
      final repo = await AiRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      final context = AiScheduleContext(ScheduleSnapshot(), 't', '合成课表');
      final ai = AiController(
        openRepository: () async => repo,
        client: AiClient(),
        key: 'unused-test',
        deepSeekKey: 'unused-test',
        now: () => DateTime.utc(2026, 10, 24, 3),
        retryDelay: (_) async {},
      );
      var calls = 0;
      try {
        await ai.load();
        await ai.openContext(context);
        await ai.configure(consent: true);
        await HttpOverrides.runZoned(
          () => ai.send('你好', () => context),
          createHttpClient: (_) => _Client(() {
            calls++;
            return _Response(429, '{}');
          }),
        );
        expect(calls, 4);
        expect(ai.retryExhausted, isTrue);
        expect(ai.spent, 0);
        expect(ai.pendingNanos, 0);
      } finally {
        ai.dispose();
        await Future<void>.delayed(Duration.zero);
      }
    },
  );
}
