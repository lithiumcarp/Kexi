import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';
import 'package:ruqiclass_p0/domain/models.dart';

class FakeClient extends AiClient {
  bool fail = false;
  int calls = 0;
  bool withTools = false;
  String? lastKey;
  bool withReasoningToolRound = false;
  final payloads = <List<Map<String, dynamic>>>[];
  @override
  Stream<AiEvent> generate({
    required String key,
    required List<Map<String, dynamic>> messages,
    required AiEffort effort,
    required int maxOutput,
    bool tools = false,
  }) async* {
    calls++;
    lastKey = key;
    withTools = tools;
    payloads.add(
      messages.map((message) => Map<String, dynamic>.from(message)).toList(),
    );
    if (withReasoningToolRound && calls == 1) {
      yield AiEvent(
        tools: [
          AiTool(
            'test-call',
            'query_schedule',
            '{"first":"2026-10-13","last":"2026-10-13"}',
          ),
        ],
        toolReasoning: 'private reasoning continuation token',
        usage: const AiUsage(1000, 40),
        done: true,
      );
      return;
    }
    yield const AiEvent(text: '你好');
    if (fail) throw const AiFailure('test fail');
    yield const AiEvent(usage: AiUsage(10000, 50), done: true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late AiRepository repo;
  late AiController ai;
  late FakeClient client;
  final context = AiScheduleContext(ScheduleSnapshot(), 'first', '演示');
  setUp(() async {
    repo = await AiRepository.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    client = FakeClient();
    ai = AiController(
      openRepository: () async => repo,
      client: client,
      key: 'test-only',
      deepSeekKey: 'deep-test-only',
      now: () => DateTime.utc(2026, 10, 13),
    );
    await repo.saveSettings({'builtInModel': 'sol'});
    await ai.load();
    await ai.openContext(context);
  });
  tearDown(() async {
    ai.dispose();
    await Future<void>.delayed(Duration.zero);
  });
  test('orb settings clamp boundary values and remain persistable', () async {
    await ai.configure(orbFraction: 2);
    expect(ai.orbFraction, 1.0);
    await ai.configure(orbFraction: -1);
    expect(ai.orbFraction, 0.0);
  });
  test('orb long-press mode persists across reloads and unrelated preference changes', () async {
    expect(ai.orbLongPressAction, AiOrbLongPressAction.move);
    await ai.configure(
      orbLongPressAction: AiOrbLongPressAction.quickAsk,
      right: false,
      orbFraction: .3,
    );
    await ai.configure(readSchedule: false);
    expect((await repo.settings())['orbLongPressAction'], 'quickAsk');
    await ai.load();
    expect(ai.orbLongPressAction, AiOrbLongPressAction.quickAsk);
    expect(ai.right, isFalse);
    expect(ai.orbFraction, .3);
    expect(ai.readSchedule, isFalse);
    expect(client.calls, 0);
    await repo.saveSettings({
      ...await repo.settings(),
      'orbLongPressAction': 'unknown-future-value',
    });
    await ai.load();
    expect(ai.orbLongPressAction, AiOrbLongPressAction.move);
  });
  test(
    'consent gates network and completed answer persists and settles',
    () async {
      await ai.send('test', () => context);
      expect(client.calls, 0);
      await ai.configure(consent: true);
      await ai.send('test', () => context);
      expect(client.calls, 1);
      expect(ai.messages.last.text, '你好');
      expect(ai.spent, 10000);
      expect((await repo.messages(ai.chatId!)).last['role'], 'assistant');
    },
  );
  test(
    'failed generation keeps reserve and partial answer, no auto retry',
    () async {
      await ai.configure(consent: true, readSchedule: false);
      client.fail = true;
      await ai.send('test', () => context);
      expect(client.calls, 1);
      expect(client.withTools, false);
      expect(ai.spent, greaterThan(10000));
      expect(ai.error, isNotNull);
      expect(ai.messages.last.text, contains('未完成'));
    },
  );
  test(
    'switching timetable isolates chats; deleting never resets quota',
    () async {
      await ai.configure(consent: true);
      await ai.send('test', () => context);
      await ai.openContext(
        AiScheduleContext(ScheduleSnapshot(), 'other', '其他'),
      );
      expect(ai.messages, isEmpty);
      expect(ai.spent, 10000);
    },
  );

  test('built-in model switch remembers consent per endpoint across reload and shares quota', () async {
    await ai.configure(consent: true, effort: AiEffort.high);
    await ai.selectBuiltInModel(AiBuiltInModel.deepseek);
    expect(ai.connection.model, 'deepseek-v4-flash-0731');
    expect(ai.consent, isFalse);
    expect(ai.effort, AiEffort.high);
    expect((await repo.settings())['builtInModel'], 'deepseek');

    await ai.load();
    expect(ai.consent, isFalse);
    await ai.configure(consent: true);
    await ai.send('deepseek request', () => context);
    expect(client.lastKey, 'deep-test-only');
    expect(client.calls, 1);
    expect(ai.spent, 10000);

    await ai.selectBuiltInModel(AiBuiltInModel.sol);
    expect(ai.consent, isTrue);
    await ai.load();
    expect(ai.consent, isTrue);
    await ai.send('gpt request', () => context);
    expect(client.lastKey, 'test-only');
    expect(client.calls, 2);
    expect(ai.spent, 20000);

    await ai.selectBuiltInModel(AiBuiltInModel.deepseek);
    await ai.load();
    expect(ai.consent, isTrue);
  });

  test(
    'switching built-in models never grants missing or withdrawn consent',
    () async {
      await ai.selectBuiltInModel(AiBuiltInModel.deepseek);
      await ai.load();
      expect(ai.consent, isFalse);
      await ai.send('not yet agreed', () => context);
      expect(client.calls, 0);

      await ai.configure(consent: true);
      await ai.selectBuiltInModel(AiBuiltInModel.sol);
      expect(ai.consent, isFalse);
      await ai.configure(consent: true);
      await ai.configure(consent: false);
      await ai.selectBuiltInModel(AiBuiltInModel.deepseek);
      await ai.load();
      expect(ai.consent, isFalse);
      await ai.selectBuiltInModel(AiBuiltInModel.sol);
      await ai.load();
      expect(ai.consent, isFalse);
      await ai.send('withdrawn consent', () => context);
      expect(client.calls, 0);
    },
  );

  test(
    'legacy consent stays valid only for the previously accepted endpoint',
    () async {
      await repo.saveSettings({
        'builtInModel': 'sol',
        'consent': true,
        'consentEndpoint': aiEndpoint,
      });
      await ai.load();
      expect(ai.consent, isTrue);
      await ai.selectBuiltInModel(AiBuiltInModel.deepseek);
      expect(ai.consent, isFalse);
      await ai.selectBuiltInModel(AiBuiltInModel.sol);
      await ai.load();
      expect(ai.consent, isTrue);
    },
  );

  test(
    'DeepSeek reasoning is sent only in ephemeral tool continuation payload',
    () async {
      await ai.selectBuiltInModel(AiBuiltInModel.deepseek);
      await ai.configure(consent: true);
      client.withReasoningToolRound = true;

      await ai.send('今天有什么课？', () => context);

      expect(client.calls, 2);
      final assistantToolCall = client.payloads[1].singleWhere(
        (message) => message['role'] == 'assistant',
      );
      expect(
        assistantToolCall['reasoning_content'],
        'private reasoning continuation token',
      );
      expect(
        ai.messages.map((message) => message.text).join('\n'),
        isNot(contains('private reasoning')),
      );
      final persisted = await repo.messages(ai.chatId!);
      expect(jsonEncode(persisted), isNot(contains('private reasoning')));
      expect(jsonEncode(persisted), isNot(contains('reasoning_content')));
    },
  );
}
