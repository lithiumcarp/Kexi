import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/ai/ai_schedule_actions.dart';
import 'package:ruqiclass_p0/ai/ai_schedule_gateway.dart';
import 'package:ruqiclass_p0/ai/ai_trusted_clock.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';

import 'ai_agent_actions_test.dart' show agentSample;
import 'ai_agent_controller_test.dart' show AgentClient;

class _Reply extends AiClient {
  bool fail = false;
  String answer = '**明天** 08:00，在 [A101](https://example.test) 上课。';
  @override
  Stream<AiEvent> generate({
    required String key,
    required List<Map<String, dynamic>> messages,
    required AiEffort effort,
    required int maxOutput,
    bool tools = false,
  }) async* {
    if (fail) {
      throw const AiFailure('请求被拒绝', retryable: true, requestRejected: true);
    }
    yield AiEvent(text: answer);
    yield const AiEvent(done: true, usage: AiUsage(100, 20));
  }
}

class _OfflineClock extends AiFixedClock {
  _OfflineClock() : super(() => DateTime(2026, 10, 22));
  @override
  Future<DateTime> synchronize() async => throw const AiTimeException();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late AiController ai;
  late AiRepository chats;
  late SqliteScheduleRepository schedule;
  late AiScheduleContext context;
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ai_completion_264_');
  });

  Future<void> open(AiClient client, {AiTrustedClock? clock}) async {
    chats = await AiRepository.open(
      path: '${directory.path}/ai.db',
      factory: databaseFactoryFfi,
    );
    schedule = await SqliteScheduleRepository.open(
      path: '${directory.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
    await schedule.save(agentSample());
    context = AiScheduleContext(await schedule.load(), 'default', '我的课表');
    ai = AiController(
      openRepository: () async => chats,
      client: client,
      key: 'test',
      deepSeekKey: 'test',
      now: () => DateTime(2026, 10, 22),
      trustedClock: clock,
      retryDelay: (_) async {},
    );
    ai.scheduleGateway = AiScheduleGateway(
      repository: schedule,
      context: () => context,
      onCommitted: () async {
        context = AiScheduleContext(await schedule.load(), 'default', '我的课表');
      },
    );
    await ai.load();
    await ai.configure(consent: true);
    await ai.openContext(context);
  }

  tearDown(() async {
    ai.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await schedule.close();
    await directory.delete(recursive: true);
  });

  test(
    'answer notification contains actual plain text without URL syntax',
    () async {
      await open(_Reply());
      await ai.send('明天课程？', () => context);
      expect(ai.error, isNull);
      expect(ai.completion!.kind, AiCompletionKind.answer);
      expect(ai.completion!.title, '回答已完成');
      expect(ai.completion!.summary, '明天 08:00，在 A101 上课。');
      expect(ai.completion!.chat, ai.chatId);
    },
  );

  test('retries exhausted publish one failure and never a success', () async {
    await open(_Reply()..fail = true);
    await ai.send('明天课程？', () => context);
    expect(ai.retryCount, 3);
    expect(ai.completion!.sequence, 1);
    expect(ai.completion!.kind, AiCompletionKind.failure);
    expect(ai.completion!.summary, contains('重新尝试 3 次'));
  });

  test(
    'offline before chat creation can notify safely without a chat ID',
    () async {
      await open(_Reply(), clock: _OfflineClock());
      await ai.send('明天课程？', () => context);
      expect(ai.chatId, isNull);
      expect(ai.completion!.chat, isNull);
      expect(ai.completion!.kind, AiCompletionKind.failure);
      expect(ai.completion!.summary, contains('未发送消息'));
    },
  );

  test('pending changes explicitly ask for approval, manual commit then reports actual result', () async {
    await open(AgentClient());
    await ai.send('把高数教室改为A502', () => context);
    expect(ai.completion!.kind, AiCompletionKind.approval);
    expect(ai.completion!.title, '操作待确认');
    expect((await schedule.load()).courses.single.room, 'A101');
    final sequence = ai.completion!.sequence;
    await ai.commitProposal(ai.messages.last.proposal!, confirmed: true);
    expect(ai.completion!.sequence, sequence + 1);
    expect(ai.completion!.kind, AiCompletionKind.operation);
    expect(ai.completion!.summary, contains('A502'));
    expect((await schedule.load()).courses.single.room, 'A502');
  });

  test('automatic operation only reports complete after save and has concrete changed content', () async {
    await open(AgentClient());
    await ai.setSchedulePermission(AiSchedulePermission.automatic);
    await ai.send('把高数教室改为A502', () => context);
    expect(ai.completion!.sequence, 1);
    expect(ai.completion!.kind, AiCompletionKind.operation);
    expect(ai.completion!.summary, contains('A502'));
    expect((await schedule.load()).courses.single.room, 'A502');
  });

  test('preview is bounded, whitespace normalized, and does not split UTF-16 emoji', () async {
    await open(_Reply());
    expect(aiCompletionPreview('## 明天\n\n**高数** | A101'), '明天 高数 A101');
    final result = aiCompletionPreview(List.filled(140, '🌊').join());
    expect(result.runes.length, 121);
    expect(result, endsWith('…'));
    expect(result, isNot(contains('�')));
  });
}
