import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';

class _SettingsRepo extends AiRepository {
  _SettingsRepo(super.db) : super.fromDatabase();
  bool fail = false;
  @override
  Future<void> saveSettings(Map<String, dynamic> settings) {
    if (fail) throw StateError('synthetic save failure');
    return super.saveSettings(settings);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late _SettingsRepo repo;
  late AiController ai;
  setUp(() async {
    final base = await AiRepository.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    repo = _SettingsRepo(base.db);
    ai = AiController(
      openRepository: () async => repo,
      key: 'test',
      deepSeekKey: 'test',
      now: () => DateTime.utc(2026, 10, 16),
    );
    await ai.load();
  });
  tearDown(() async {
    ai.dispose();
    await Future<void>.delayed(Duration.zero);
  });
  test('five presets persist the exact model and reasoning pair', () async {
    expect(AiPreset.values.map((p) => p.english), [
      'Low',
      'High',
      'Max',
      'Medium',
      'High',
    ]);
    for (final preset in AiPreset.values) {
      await ai.selectPreset(preset);
      await ai.load();
      expect(ai.preset, preset);
      expect(ai.builtInModel, preset.model);
      expect(ai.effort, preset.effort);
      expect(ai.connection.effortFor(ai.effort), preset.english.toLowerCase());
    }
  });
  test('failed preset save keeps both prior parameters and consent', () async {
    await ai.configure(consent: true);
    final previous = ai.preset;
    final saved = await repo.settings();
    repo.fail = true;
    await expectLater(ai.selectPreset(AiPreset.deepResearch), throwsStateError);
    expect(ai.preset, previous);
    expect(ai.consent, isTrue);
    expect(ai.configuring, isFalse);
    expect(await repo.settings(), saved);
  });
  test(
    'each service needs its own first consent and remembers it across presets',
    () async {
      await ai.configure(consent: true);
      await ai.selectPreset(AiPreset.deep);
      expect(ai.consent, isTrue);
      await ai.selectPreset(AiPreset.research);
      expect(ai.consent, isFalse);
      await ai.configure(consent: true);
      await ai.selectPreset(AiPreset.light);
      expect(ai.consent, isTrue);
      await ai.selectPreset(AiPreset.deepResearch);
      await ai.load();
      expect(ai.consent, isTrue);
      await ai.configure(consent: false);
      await ai.selectPreset(AiPreset.quick);
      expect(ai.consent, isFalse);
    },
  );
  test('legacy GPT low maps to the available research preset', () async {
    await repo.saveSettings({'builtInModel': 'sol', 'effort': 'low'});
    await ai.load();
    expect(ai.preset, AiPreset.research);
    expect(ai.effort, AiEffort.medium);
  });
}
