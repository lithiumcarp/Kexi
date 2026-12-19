import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';
import 'package:ruqiclass_p0/ai/ai_secret_store.dart';
import 'package:ruqiclass_p0/domain/models.dart';

class EmptyVault implements AiSecretStore {
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String s) async {}
  @override
  Future<void> clear() async {}
}

class Flaky extends AiClient {
  int calls = 0, failures = 3;
  bool partial = false, auth = false;
  @override
  Stream<AiEvent> generate({
    required String key,
    required List<Map<String, dynamic>> messages,
    required AiEffort effort,
    required int maxOutput,
    bool tools = false,
  }) async* {
    calls++;
    if (auth) throw const AiFailure('认证错误');
    if (partial) {
      yield const AiEvent(stage: 'thinking');
      yield const AiEvent(text: '已经输出');
      throw const AiFailure('超时', retryable: true);
    }
    if (calls <= failures) {
      throw const AiFailure('繁忙', retryable: true, requestRejected: true);
    }
    yield const AiEvent(text: '成功');
    yield const AiEvent(usage: AiUsage(1000, 2), done: true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late AiRepository repo;
  late AiController ai;
  late Flaky client;
  final now = DateTime.utc(2026, 10, 14),
      c = AiScheduleContext(ScheduleSnapshot(), 't', '演示');
  setUp(() async {
    repo = await AiRepository.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    client = Flaky();
    ai = AiController(
      openRepository: () async => repo,
      client: client,
      key: 'test-key',
      now: () => now,
      secretStore: EmptyVault(),
      retryDelay: (_) async {},
    );
    await repo.saveSettings({'builtInModel': 'sol'});
    await ai.load();
    await ai.openContext(c);
    await ai.configure(consent: true);
  });
  tearDown(() async {
    ai.dispose();
    await Future<void>.delayed(Duration.zero);
  });
  test('initial plus three retries produce one user message and distinct billed attempts', () async {
    await ai.send('test', () => c);
    expect(client.calls, 4);
    expect(ai.error, isNull);
    expect(ai.messages.where((m) => m.role == 'user').length, 1);
    expect(ai.messages.last.text, '成功');
    expect((await repo.statistics(now))['requests'], 4);
    expect(ai.pendingNanos, 0);
    expect(ai.spent, 1000);
  });
  test('four unresponsive attempts surface exhausted error', () async {
    client.failures = 10;
    await ai.send('test', () => c);
    expect(client.calls, 4);
    expect(ai.retryExhausted, true);
    expect(ai.error, isNotNull);
  });
  test('partial output and credential errors never trigger hidden duplicate requests', () async {
    client.partial = true;
    await ai.send('test', () => c);
    expect(client.calls, 1);
    expect(ai.messages.last.text, contains('已经输出'));
    expect(ai.messages.last.waitTime, isNotNull);
    expect(ai.messages.last.thinkingObserved, true);
    final stored = (await repo.messages(ai.chatId!)).last;
    expect(stored['wait_ms'], isNotNull);
    expect(stored['thinking_observed'], 1);
    client.partial = false;
    client.auth = true;
    await ai.send('another', () => c);
    expect(client.calls, 2);
  });
  test(
    'stop during retry wait aborts promptly without another request',
    () async {
      ai.dispose();
      await Future<void>.delayed(Duration.zero);
      final second = await AiRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      repo = second;
      final entered = Completer<void>(), gate = Completer<void>();
      ai = AiController(
        openRepository: () async => repo,
        client: client,
        key: 'test-key',
        now: () => now,
        secretStore: EmptyVault(),
        retryDelay: (_) {
          entered.complete();
          return gate.future;
        },
      );
      await repo.saveSettings({'builtInModel': 'sol'});
      await ai.load();
      await ai.openContext(c);
      await ai.configure(consent: true);
      final send = ai.send('cancel', () => c);
      await entered.future;
      ai.stop();
      await send.timeout(const Duration(seconds: 1));
      expect(client.calls, 1);
      expect(ai.busy, false);
      gate.complete();
    },
  );
  test(
    'personal API bypasses both shared limits and has independent statistics',
    () async {
      await repo.reserve('full', now, aiBudgetNanos);
      await ai.refreshBudget();
      expect(ai.remaining, 0);
      await ai.configurePersonal(
        config: AiConnection.custom(
          endpoint: 'https://example.test',
          model: 'own',
        ),
        key: 'own-test-key',
        enabled: true,
      );
      await ai.configure(consent: true);
      client.failures = 0;
      await ai.send('private', () => c);
      expect(client.calls, 1);
      expect(ai.error, isNull);
      expect(await repo.spent(now), aiBudgetNanos);
      expect((await repo.statistics(now, personal: true))['requests'], 1);
    },
  );
}
