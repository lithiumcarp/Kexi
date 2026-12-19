import 'dart:convert';
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/ai/ai_schedule_actions.dart';
import 'package:ruqiclass_p0/ai/ai_schedule_gateway.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';

import 'ai_agent_actions_test.dart' show agentSample;

class AgentClient extends AiClient {
  int calls = 0;
  bool catalogFirst = true;
  Future<void> Function()? beforeProposal;
  final requests = <List<Map<String, dynamic>>>[];
  List<Map<String, dynamic>> operations = [
    {'type': 'update_course', 'course_id': 'c1', 'room': 'A502'},
  ];
  @override
  Stream<AiEvent> generate({
    required String key,
    required List<Map<String, dynamic>> messages,
    required AiEffort effort,
    required int maxOutput,
    bool tools = false,
  }) async* {
    calls++;
    requests.add(
      (jsonDecode(jsonEncode(messages)) as List)
          .map((m) => Map<String, dynamic>.from(m as Map))
          .toList(),
    );
    if (!(catalogFirst && calls == 1)) await beforeProposal?.call();
    yield AiEvent(
      done: true,
      usage: const AiUsage(100, 50),
      tools: [
        if (catalogFirst && calls == 1)
          AiTool('catalog', 'describe_schedule', '{}')
        else
          AiTool(
            'proposal',
            'propose_schedule_changes',
            jsonEncode({'operations': operations}),
          ),
      ],
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Directory dir;
  late SqliteScheduleRepository schedule;
  late AiRepository chats;
  late AiController ai;
  late AiScheduleContext context;
  late AgentClient client;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('agent_controller_');
    schedule = await SqliteScheduleRepository.open(
      path: '${dir.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
    await schedule.save(agentSample());
    context = AiScheduleContext(await schedule.load(), 'default', '我的课表');
    chats = await AiRepository.open(
      path: '${dir.path}/ai.db',
      factory: databaseFactoryFfi,
    );
    client = AgentClient();
    ai = AiController(
      openRepository: () async => chats,
      client: client,
      key: 'test',
      deepSeekKey: 'test',
      now: () => DateTime(2026, 10, 18),
    );
    ai.scheduleGateway = AiScheduleGateway(
      repository: schedule,
      context: () => context,
      onCommitted: () async {
        context = AiScheduleContext(await schedule.load(), 'default', '我的课表');
      },
    );
    await ai.load();
    await ai.openContext(context);
    await ai.configure(consent: true);
  });
  tearDown(() async {
    ai.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await schedule.close();
    await dir.delete(recursive: true);
  });
  test('default confirmation: catalog then proposal, no write until user confirms; persists card', () async {
    await ai.send('把高数教室改成A502', () => context);
    expect(client.calls, 2);
    expect((await schedule.load()).courses.single.room, 'A101');
    final p = ai.messages.last.proposal!;
    expect(p.state, 'pending');
    expect(ai.messages.last.text, contains('尚未写入'));
    expect((await chats.messages(ai.chatId!)).last['action'], isNotNull);
    final chatId = ai.chatId!;
    await ai.commitProposal(p, confirmed: true);
    expect((await schedule.load()).courses.single.room, 'A502');
    expect(p.state, 'applied');
    await ai.selectChat(chatId);
    expect(ai.messages.last.proposal!.state, 'applied');
    await ai.commitProposal(p, confirmed: true);
    expect((await schedule.agentHistory('default')).length, 1);
  });
  test('read-only and revoked consent block writes', () async {
    await ai.setSchedulePermission(AiSchedulePermission.readOnly);
    client.catalogFirst = false;
    await ai.send('修改教室', () => context);
    expect(ai.messages.last.proposal, isNull);
    expect(ai.error, contains('未授权'));
    expect((await schedule.load()).courses.single.room, 'A101');
    await ai.setSchedulePermission(AiSchedulePermission.confirm);
    client.calls = 0;
    client.catalogFirst = true;
    await ai.send('修改教室', () => context);
    final p = ai.messages.last.proposal!;
    await ai.configure(consent: false);
    await expectLater(ai.commitProposal(p, confirmed: true), throwsA(anything));
    expect((await schedule.load()).courses.single.room, 'A101');
  });
  test('automatic approval persists and undo always asks', () async {
    await ai.setSchedulePermission(AiSchedulePermission.automatic);
    await ai.send('修改教室', () => context);
    expect(ai.messages.last.proposal!.state, 'applied');
    await ai.load();
    expect(ai.schedulePermission, AiSchedulePermission.automatic);
    expect((await schedule.load()).courses.single.room, 'A502');
    final undo = await ai.prepareUndo();
    expect(ai.canAutoApply(undo), isFalse);
    await ai.commitProposal(undo, confirmed: true);
    expect((await schedule.load()).courses.single.room, 'A101');
  });
  test('discard is durable; pending card cannot later be executed', () async {
    await ai.send('修改教室', () => context);
    final p = ai.messages.last.proposal!;
    await ai.discardProposal(p);
    await ai.selectChat(ai.chatId!);
    expect(ai.messages.last.proposal!.state, 'dismissed');
    await expectLater(ai.commitProposal(p, confirmed: true), throwsA(anything));
  });
  test('actual three-operation response auto commits once while four stays pending', () async {
    await ai.setSchedulePermission(AiSchedulePermission.automatic);
    client.operations = [
      {'type': 'update_course', 'course_id': 'c1', 'room': '三条-A502'},
      {'type': 'update_course', 'course_id': 'c1', 'teacher': '测试教师'},
      {'type': 'update_course', 'course_id': 'c1', 'short_name': '测试简称'},
    ];
    await ai.send('修改三项', () => context);
    expect(ai.messages.last.proposal!.state, 'applied');
    final saved = await schedule.load();
    expect(saved.courses.single.room, '三条-A502');
    expect(saved.courses.single.teacher, '测试教师');
    expect(saved.courses.single.shortName, '测试简称');
    expect(await schedule.agentHistory('default'), hasLength(1));
    client.operations = [
      ...client.operations,
      {'type': 'update_course', 'course_id': 'c1', 'room': '四条-不得自动写入'},
    ];
    await ai.send('修改四项', () => context);
    expect(ai.messages.last.proposal!.state, 'pending');
    expect((await schedule.load()).revision, saved.revision);
    expect((await schedule.load()).courses.single.room, '三条-A502');
    await ai.discardProposal(ai.messages.last.proposal!);
    expect(await schedule.agentHistory('default'), hasLength(1));
  });
  test('automatic approval accepts three low-risk changes and asks for four or risky operations', () async {
    await ai.setSchedulePermission(AiSchedulePermission.automatic);
    await ai.send('修改教室', () => context);
    final saved = ai.messages.last.proposal!;
    expect(saved.state, 'applied');
    AiScheduleProposal batch(List<Map<String, dynamic>> operations) =>
        AiScheduleProposal(
          id: 'threshold',
          timetableId: 'default',
          revision: context.snapshot.revision,
          operations: operations,
          items: const [],
          createdMillis: DateTime.now().millisecondsSinceEpoch,
        );
    final op = {'type': 'update_course', 'course_id': 'c1', 'room': 'A502'};
    expect(ai.canAutoApply(batch([op, op, op])), isTrue);
    expect(ai.canAutoApply(batch([op, op, op, op])), isFalse);
    expect(
      ai.canAutoApply(
        batch([
          {'type': 'remove_meeting', 'rule_id': 'r1'},
        ]),
      ),
      isFalse,
    );
    expect(ai.canAutoApply(await ai.prepareUndo()), isFalse);
  });
  test(
    'legacy scoped auto grant is not silently expanded on upgrade',
    () async {
      await chats.saveSettings({
        ...await chats.settings(),
        'agentPermission': 'automatic',
        'agentAutoScopes': ['single'],
        'agentAutoTimetable': 'default',
        'agentApprovalVersion': 1,
      });
      await ai.load();
      expect(ai.schedulePermission, AiSchedulePermission.confirm);
      await ai.setSchedulePermission(AiSchedulePermission.automatic);
      await ai.load();
      expect(ai.schedulePermission, AiSchedulePermission.automatic);
    },
  );
  test(
    'manual edit after query blocks the in-flight automatic proposal',
    () async {
      await ai.setSchedulePermission(AiSchedulePermission.automatic);
      final reached = Completer<void>(), resume = Completer<void>();
      client.beforeProposal = () async {
        if (!reached.isCompleted) reached.complete();
        await resume.future;
      };
      final sending = ai.send('修改教室', () => context);
      await reached.future;
      final manual = AiScheduleActions.preview(context.snapshot, [
        {'type': 'update_course', 'course_id': 'c1', 'room': '人工修改的教室'},
      ], 'manual');
      await schedule.save(manual.snapshot);
      context = AiScheduleContext(await schedule.load(), 'default', '我的课表');
      resume.complete();
      await sending;
      expect((await schedule.load()).courses.single.room, '人工修改的教室');
      expect(await schedule.agentHistory('default'), isEmpty);
      expect(ai.error, contains('课表已变化'));
      expect(ai.messages.where((m) => m.proposal != null), isEmpty);
    },
  );
  test(
    'subsequent request contains authoritative action status and preview',
    () async {
      await ai.send('修改教室', () => context);
      await ai.commitProposal(ai.messages.last.proposal!, confirmed: true);
      await ai.send('上次修改好了吗', () => context);
      final history = client.requests[2]
          .where((m) => m['role'] == 'assistant')
          .toList();
      expect(history.single['content'], contains('已保存到课表'));
      expect(history.single['content'], contains('A502'));
    },
  );
}
