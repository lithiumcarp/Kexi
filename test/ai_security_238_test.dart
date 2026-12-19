import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/ai/ai_trusted_clock.dart';
import 'package:ruqiclass_p0/domain/models.dart';

class _OfflineClock implements AiTrustedClock {
  @override
  DateTime? get now => null;
  @override
  Future<void> refresh() async {}
  @override
  Future<DateTime> synchronize() async => throw const AiTimeException();
}

class _Client extends AiClient {
  int calls = 0;
  String? usedKey;
  @override
  Stream<AiEvent> generate({
    required String key,
    required List<Map<String, dynamic>> messages,
    required AiEffort effort,
    required int maxOutput,
    bool tools = false,
  }) async* {
    calls++;
    usedKey = key;
    yield const AiEvent(text: 'ok');
    yield const AiEvent(done: true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  final schedule = AiScheduleContext(ScheduleSnapshot(), 'one', 'test');
  test(
    'failed calibration performs no model call, reserve or chat write',
    () async {
      final repo = await AiRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      final client = _Client();
      final ai = AiController(
        openRepository: () async => repo,
        client: client,
        deepSeekKey: 'synthetic',
        trustedClock: _OfflineClock(),
      );
      addTearDown(ai.dispose);
      await ai.load();
      await ai.openContext(schedule);
      await ai.configure(consent: true);
      await ai.send('hello', () => schedule);
      expect(client.calls, 0);
      expect(await repo.db.query('requests'), isEmpty);
      expect(await repo.chats('one'), isEmpty);
      expect(ai.error, contains('校准'));
      expect(ai.busy, false);
    },
  );
  test('native shared bootstrap uses provider mapping and corrupt personal vault stays recoverable', () async {
    const channel = MethodChannel('app.ruqiclass.carp/ai-secrets');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'builtIns') {
            return {'sol': 'synthetic-sol', 'deepseek': 'synthetic-deep'};
          }
          if (call.method == 'read') throw PlatformException(code: 'corrupt');
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final repo = await AiRepository.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    final ai = AiController(
      openRepository: () async => repo,
      now: () => DateTime.utc(2026, 10, 15),
    );
    addTearDown(ai.dispose);
    await ai.load();
    expect(ai.ready, true);
    expect(ai.credentialError, true);
    expect(ai.builtInModel, AiBuiltInModel.deepseek);
    // R12 BYO: shipped builds never read shared keys, even if the channel
    // offers them; the user must connect their own service.
    expect(ai.configured, false);
    expect(ai.needsProvider, true);
    await expectLater(ai.configure(consent: true), throwsStateError);
  });
}
