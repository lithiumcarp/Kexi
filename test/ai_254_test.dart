import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/ai/ai_chat_text.dart';
import 'package:ruqiclass_p0/ai/ai_background.dart';
import 'package:ruqiclass_p0/domain/models.dart';

class HeldClient extends AiClient {
  final release = Completer<void>();
  bool cancelled = false;
  @override
  void cancel() {
    cancelled = true;
  }

  @override
  Stream<AiEvent> generate({
    required String key,
    required List<Map<String, dynamic>> messages,
    required AiEffort effort,
    required int maxOutput,
    bool tools = false,
  }) async* {
    yield const AiEvent(stage: 'thinking');
    await release.future;
    yield const AiEvent(text: '已完成');
    yield const AiEvent(done: true, usage: AiUsage(50, 20));
  }
}

class TrackedBackground extends AiBackgroundTask {
  int started = 0, finished = 0;
  @override
  Future<bool> start({
    void Function()? onExpired,
    void Function()? onUnavailable,
  }) async {
    started++;
    return true;
  }

  @override
  Future<void> finish() async {
    finished++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  test(
    'background task releases on explicit stop without completion notification',
    () async {
      final repo = await AiRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      final client = HeldClient(), task = TrackedBackground();
      final ai = AiController(
        openRepository: () async => repo,
        client: client,
        key: 'test',
        deepSeekKey: 'test',
        backgroundTask: task,
        now: () => DateTime(2026, 10, 19),
      );
      final c = AiScheduleContext(ScheduleSnapshot(), 'one', '测试');
      await ai.load();
      await ai.configure(consent: true);
      await ai.openContext(c);
      final pending = ai.send('问题', () => c);
      while (ai.messages.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      ai.stop();
      client.release.complete();
      await pending;
      expect(task.started, 1);
      expect(task.finished, 1);
      expect(ai.completion, isNull);
      expect(ai.busy, isFalse);
      expect(client.cancelled, isTrue);
      ai.dispose();
      await Future<void>.delayed(Duration.zero);
    },
  );
  test(
    'only public summary field is displayed; tool reasoning remains ephemeral',
    () async {
      final events = await aiParseSse(
        Stream.value(
          utf8.encode(
            'data: {"choices":[{"delta":{"reasoning_content":"PRIVATE","reasoning_summary":"正在核对课程"}}]}\n\ndata: [DONE]\n\n',
          ),
        ),
      ).toList();
      expect(events.map((e) => e.publicSummary).join(), '正在核对课程');
      expect(events.map((e) => e.text).join(), isNot(contains('PRIVATE')));
      expect(events.last.toolReasoning, 'PRIVATE');
    },
  );
  test(
    'reopening same timetable keeps live request and records send time',
    () async {
      final repo = await AiRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      final client = HeldClient();
      final ai = AiController(
        openRepository: () async => repo,
        client: client,
        key: 'test',
        deepSeekKey: 'test',
        now: () => DateTime(2026, 10, 19, 14, 32),
      );
      final c = AiScheduleContext(ScheduleSnapshot(), 'one', '测试');
      await ai.load();
      await ai.configure(consent: true);
      await ai.openContext(c);
      final pending = ai.send('问题', () => c);
      while (ai.messages.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await ai.openContext(c);
      expect(client.cancelled, isFalse);
      client.release.complete();
      await pending;
      expect(ai.error, isNull);
      expect(
        (await repo.messages(ai.chatId!)).first['sent_ms'],
        DateTime(2026, 10, 19, 14, 32).millisecondsSinceEpoch,
      );
      ai.dispose();
      await Future<void>.delayed(Duration.zero);
    },
  );
  test(
    'private thinking deltas do not spam state or become public summaries',
    () async {
      final events = await aiParseSse(
        Stream.value(
          utf8.encode(
            'data: {"choices":[{"delta":{"reasoning_content":"private one"}}]}\n\ndata: {"choices":[{"delta":{"reasoning_content":"private two"}}]}\n\ndata: [DONE]\n\n',
          ),
        ),
      ).toList();
      expect(events.where((e) => e.stage == 'thinking').length, 1);
      expect(events.where((e) => e.text.contains('private')), isEmpty);
    },
  );
  testWidgets(
    'table renders as a real horizontal table without nested vertical scrollers',
    (t) async {
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 280,
              child: AiChatText(
                text: '| 课程 | 地点 |\n| :--- | ---: |\n| 数学 | A505 |\n| 英语 | A602 |',
                style: TextStyle(fontSize: 15),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(Table), findsOneWidget);
      expect(find.text('A505'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
