import 'dart:convert';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/ai/ai_secret_store.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';

class MemorySecrets implements AiSecretStore {
  String? value;
  bool fail = false;
  @override
  Future<String?> read() async {
    if (fail) throw const AiSecretStoreException();
    return value;
  }

  @override
  Future<void> write(String s) async {
    if (fail) throw const AiSecretStoreException();
    value = s;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  test('personal API consent cannot authorize a built-in model at the same endpoint', () async {
    final repo = await AiRepository.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    final ai = AiController(
      openRepository: () async => repo,
      secretStore: MemorySecrets(),
      key: 'test-only',
      now: () => DateTime.utc(2026, 10, 16),
    );
    await ai.load();
    await ai.configurePersonal(
      config: AiConnection.custom(endpoint: aiEndpoint, model: 'own'),
      enabled: true,
      key: 'own-test-only',
    );
    await ai.configure(consent: true);
    await ai.clearPersonal();
    await ai.selectBuiltInModel(AiBuiltInModel.sol);
    await ai.load();
    expect(ai.consent, isFalse);
    ai.dispose();
    await Future<void>.delayed(Duration.zero);
  });

  test('source switch revokes consent even if usage refresh fails', () async {
    final base = await AiRepository.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    final repo = FailingQuota(base.db);
    final ai = AiController(
      openRepository: () async => repo,
      secretStore: MemorySecrets(),
      key: 'test-key',
    );
    await ai.load();
    await ai.configure(consent: true);
    repo.fail = true;
    await expectLater(
      ai.configurePersonal(
        config: AiConnection.custom(
          endpoint: 'https://example.test',
          model: 'own',
        ),
        enabled: true,
        key: 'own-test-key',
      ),
      throwsStateError,
    );
    expect(ai.consent, false);
    expect(ai.configuring, false);
    repo.fail = false;
    await ai.configure(consent: true);
    repo.fail = true;
    await expectLater(ai.clearPersonal(), throwsStateError);
    expect(ai.consent, false);
    expect(ai.usePersonal, false);
    ai.dispose();
    await Future<void>.delayed(Duration.zero);
  });
  test('personal config resets consent, preserves budget, and never puts key in SQLite', () async {
    final repo = await AiRepository.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    final secrets = MemorySecrets();
    final ai = AiController(
      openRepository: () async => repo,
      secretStore: secrets,
      key: 'built-in-test',
    );
    await ai.load();
    await ai.configure(consent: true);
    await repo.reserve('before', DateTime.now(), 10000);
    await ai.refreshBudget();
    final config = AiConnection.custom(
      endpoint: 'https://example.test/v1',
      model: 'own-model',
    );
    await ai.configurePersonal(
      config: config,
      key: 'owner-test-key',
      enabled: true,
    );
    expect(ai.usePersonal, true);
    expect(ai.consent, false);
    expect(ai.spent, 10000);
    expect(
      jsonEncode(await repo.settings()),
      isNot(contains('owner-test-key')),
    );
    await ai.configure(consent: true);
    expect((await repo.settings())['consentEndpoint'], config.endpoint);
    await expectLater(
      ai.configurePersonal(
        config: AiConnection.custom(
          endpoint: 'https://other.test/v1',
          model: 'own-model',
        ),
        enabled: true,
      ),
      throwsArgumentError,
    );
    expect(ai.connection.host, 'example.test');
    secrets.fail = true;
    await expectLater(
      ai.configurePersonal(config: config, key: 'new-test-key', enabled: true),
      throwsA(isA<AiSecretStoreException>()),
    );
    expect(ai.consent, true);
    expect(ai.configuring, false);
    await ai.clearPersonal();
    expect(ai.usePersonal, false);
    expect(ai.consent, false);
    expect(await repo.spent(DateTime.now()), 10000);
    ai.dispose();
    await Future<void>.delayed(Duration.zero);
  });
  test('settings save locks concurrent mutations and rejects unsupported deep mode', () async {
    final base = await AiRepository.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    final repo = DelayedPreferences(base.db);
    final ai = AiController(
      openRepository: () async => repo,
      secretStore: MemorySecrets(),
    );
    await ai.load();
    repo.gate = Completer<void>();
    final first = ai.configure(readSchedule: false);
    expect(ai.configuring, true);
    await expectLater(ai.configure(consent: true), throwsStateError);
    repo.gate!.complete();
    await first;
    expect(ai.readSchedule, false);
    expect(ai.configuring, false);
    await ai.configurePersonal(
      config: AiConnection.custom(
        endpoint: 'https://example.test',
        model: 'plain',
        reasoning: false,
      ),
      key: 'test-key',
      enabled: true,
    );
    await expectLater(ai.configure(effort: AiEffort.high), throwsStateError);
    expect(ai.effort, AiEffort.medium);
    ai.dispose();
    await Future<void>.delayed(Duration.zero);
  });
  test(
    'unreadable vault can be removed without deleting quota or chat',
    () async {
      final repo = await AiRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      final secrets = MemorySecrets()..fail = true;
      await repo.reserve('persisted', DateTime.now(), 12000);
      final ai = AiController(
        openRepository: () async => repo,
        secretStore: secrets,
      );
      await ai.load();
      expect(ai.ready, true);
      expect(ai.credentialError, true);
      secrets.fail = false;
      await ai.recoverCredentials();
      expect(ai.ready, true);
      expect(ai.credentialError, false);
      expect(ai.spent, 12000);
      expect(ai.consent, false);
      expect(ai.usePersonal, false);
      ai.dispose();
      await Future<void>.delayed(Duration.zero);
    },
  );
}

class DelayedPreferences extends AiRepository {
  DelayedPreferences(super.db) : super.fromDatabase();
  Completer<void>? gate;
  @override
  Future<void> saveSettings(Map<String, dynamic> settings) async {
    await gate?.future;
    await super.saveSettings(settings);
  }
}

class FailingQuota extends AiRepository {
  FailingQuota(super.db) : super.fromDatabase();
  bool fail = false;
  @override
  Future<AiQuotaSnapshot> quota(DateTime now, {bool advance = true}) {
    if (fail) throw StateError('synthetic storage read failure');
    return super.quota(now, advance: advance);
  }
}
