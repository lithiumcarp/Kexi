import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';
import 'package:ruqiclass_p0/ai/ai_answer_blocks.dart';

import 'ai_agent_actions_test.dart' show agentSample;

class _UiClient extends AiClient {
  final requests = <List<Map<String, dynamic>>>[];
  @override
  Stream<AiEvent> generate({
    required String key,
    required List<Map<String, dynamic>> messages,
    required AiEffort effort,
    required int maxOutput,
    bool tools = false,
  }) async* {
    requests.add(jsonDecode(jsonEncode(messages)).cast<Map<String, dynamic>>());
    expect(maxOutput, greaterThanOrEqualTo(1024));
    expect(messages.first['content'], contains('kexi-ui'));
    if (messages.last['role'] != 'tool') {
      yield AiEvent(
        done: true,
        usage: const AiUsage(100, 10),
        tools: [
          AiTool(
            'query',
            'query_schedule',
            '{"first":"2026-10-26","last":"2026-10-26"}',
          ),
        ],
      );
    } else {
      final data = jsonDecode(messages.last['content'] as String);
      final course = data['courses'].single;
      final raw = jsonEncode({
        'type': 'timeline',
        'title': '课程安排',
        'summary': '已查询到1节课程',
        'items': [
          {
            'label': course['start'],
            'title': course['name'],
            'detail': course['room'],
          },
        ],
      });
      final output = '根据查询结果：\n```kexi-ui\n$raw\n```';
      for (var i = 0; i < output.length; i += 9) {
        yield AiEvent(
          text: output.substring(i, (i + 9).clamp(0, output.length)),
        );
      }
      yield const AiEvent(done: true, usage: AiUsage(200, 30));
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  test('real query to structured answer persists and reopens with authoritative refs', () async {
    final dir = await Directory.systemTemp.createTemp('ui267_');
    final repo = await AiRepository.open(
      path: '${dir.path}/ai.db',
      factory: databaseFactoryFfi,
    );
    final client = _UiClient();
    final ai = AiController(
      openRepository: () async => repo,
      client: client,
      key: 'test',
      deepSeekKey: 'test',
      now: () => DateTime(2026, 10, 24),
    );
    final context = AiScheduleContext(agentSample(), 'default', '测试课表');
    try {
      await ai.load();
      await ai.openContext(context);
      await ai.configure(consent: true);
      await ai.send('请查询26日课程并用时间线说明', () => context);
      expect(ai.error, isNull);
      expect(client.requests.length, 2);
      expect(ai.messages.last.refs.single['room'], 'A101');
      final block = aiAnswerBlocks(ai.messages.last.text)
          .whereType<AiUiBlock>()
          .single;
      expect(block.node!.data['items'].single['title'], '高数');
      expect(ai.completion!.summary, contains('课程安排'));
      expect(ai.completion!.summary, isNot(contains('"type"')));
      final chat = ai.chatId!;
      ai.newChat();
      await ai.selectChat(chat);
      expect(
        aiAnswerBlocks(ai.messages.last.text).whereType<AiUiBlock>().length,
        1,
      );
      expect(ai.messages.last.refs.single['room'], 'A101');
    } finally {
      ai.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await dir.delete(recursive: true);
    }
  });
}
