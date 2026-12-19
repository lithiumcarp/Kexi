import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/domain/models.dart';

class GateRepository extends AiRepository {
  GateRepository(super.db) : super.fromDatabase();
  String? stage;
  final entered = Completer<void>();
  final released = Completer<void>();
  Future<void> gate(String name) async {
    if (stage != name) return;
    stage = null;
    entered.complete();
    await released.future;
  }

  @override
  Future<void> reserve(
    String id,
    DateTime now,
    int nanos, {
    bool personal = false,
  }) async {
    await gate('reserve');
    await super.reserve(id, now, nanos, personal: personal);
  }

  @override
  Future<int> createChat(String timetable, String title) async {
    await gate('create');
    return super.createChat(timetable, title);
  }

  @override
  Future<void> addMessage(
    int chat,
    String role,
    String text, {
    String? effort,
    List<Map<String, dynamic>> refs = const [],
    int? waitMillis,
    bool? thinkingObserved,
    Map<String, dynamic>? action,
    DateTime? sentAt,
  }) async {
    if (role == 'assistant') await gate('assistant');
    await super.addMessage(
      chat,
      role,
      text,
      effort: effort,
      refs: refs,
      waitMillis: waitMillis,
      thinkingObserved: thinkingObserved,
      action: action,
      sentAt: sentAt,
    );
  }
}

class ControlledClient extends AiClient {
  int calls = 0;
  String failure = '';
  VoidCallback? onUsage;
  @override
  Stream<AiEvent> generate({
    required String key,
    required List<Map<String, dynamic>> messages,
    required AiEffort effort,
    required int maxOutput,
    bool tools = false,
  }) async* {
    calls++;
    if (failure.isNotEmpty) {
      yield const AiEvent(usage: AiUsage(100, 1));
      onUsage?.call();
      if (failure == 'error') throw const AiFailure('interrupted');
      return;
    }
    yield const AiEvent(text: 'A reply');
    yield const AiEvent(usage: AiUsage(10000, 50), done: true);
  }
}

typedef VoidCallback = void Function();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late GateRepository repo;
  late AiController ai;
  late ControlledClient client;
  late AiScheduleContext current;
  final first = AiScheduleContext(ScheduleSnapshot(), 'A', 'A');
  final second = AiScheduleContext(ScheduleSnapshot(), 'B', 'B');
  setUp(() async {
    final opened = await AiRepository.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    repo = GateRepository(opened.db);
    client = ControlledClient();
    ai = AiController(
      openRepository: () async => repo,
      client: client,
      key: 'test-only',
      now: () => DateTime.utc(2026, 10, 13),
      retryDelay: (_) async {},
    );
    await repo.saveSettings({'builtInModel': 'sol'});
    current = first;
    await ai.load();
    await ai.openContext(first);
    await ai.configure(consent: true);
  });
  tearDown(() async {
    ai.dispose();
    await Future<void>.delayed(Duration.zero);
  });
  test('stop while reservation waits never starts network', () async {
    repo.stage = 'reserve';
    final task = ai.send('Question A', () => current);
    await repo.entered.future;
    ai.stop();
    repo.released.complete();
    await task;
    expect(client.calls, 0);
    expect(ai.error, contains('停止'));
    expect(ai.spent, 0);
    expect(ai.pendingNanos, 0);
  });
  for (final stage in ['create', 'assistant']) {
    test('context switch during $stage cannot publish A into B', () async {
      repo.stage = stage;
      final task = ai.send('Question A', () => current);
      await repo.entered.future;
      current = second;
      await ai.openContext(second);
      repo.released.complete();
      await task;
      expect(ai.timetableId, 'B');
      expect(ai.messages, isEmpty);
      expect(ai.chatId, isNull);
      expect(ai.error, isNull);
      expect(await repo.chats('B'), isEmpty);
      if (stage == 'assistant') {
        final chat = (await repo.chats('A')).single;
        expect(
          (await repo.messages(chat['id'] as int)).last['text'],
          'A reply',
        );
      } else {
        expect(client.calls, 0);
      }
    });
  }
  for (final failure in ['eof', 'error', 'cancel']) {
    test(
      'early usage followed by $failure settles the reported usage',
      () async {
        client.failure = failure;
        if (failure == 'cancel') client.onUsage = ai.stop;
        await ai.send('Question A', () => current);
        final rows = await repo.db.query('requests');
        expect(rows.single['settled'], 100);
        expect(rows.length, 1);
        expect(ai.spent, 100);
        expect(ai.pendingNanos, 0);
      },
    );
  }
}
