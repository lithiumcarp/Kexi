import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  test('old text consent never authorizes audio; voice grant persists and global withdrawal revokes it', () async {
    final repo = await AiRepository.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    final ai = AiController(
      openRepository: () async => repo,
      key: 'test',
      deepSeekKey: 'test',
      now: () => DateTime(2026, 10, 22),
    );
    addTearDown(ai.dispose);
    await ai.load();
    await ai.configure(consent: true);
    expect(ai.voiceConsent, isFalse);
    await ai.setVoiceConsent(true);
    await ai.configure(readSchedule: false);
    await ai.load();
    expect(ai.voiceConsent, isTrue);
    await ai.configure(consent: false);
    await ai.load();
    expect(ai.voiceConsent, isFalse);
    await ai.configure(consent: true);
    expect(ai.voiceConsent, isFalse);
  });
}
