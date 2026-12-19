import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';

void main() {
  sqfliteFfiInit();
  late AiRepository repo;
  final now = DateTime.utc(2026, 10, 12, 16);
  setUp(() async {
    repo = await AiRepository.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
  });
  tearDown(() async {
    await repo.close();
  });
  test('pending reservation prevents overspend; duplicate settlement is idempotent', () async {
    await repo.reserve('a', now, aiBudgetNanos - 1000);
    await expectLater(repo.reserve('b', now, 1001), throwsStateError);
    await repo.settle('a', const AiUsage(500, 2));
    await repo.settle('a', const AiUsage(100, 1));
    expect(await repo.spent(now), 500);
  });
  test('clock rollback cannot mint a fresh day budget', () async {
    await repo.reserve('a', now, 5000);
    expect(await repo.spent(now.subtract(const Duration(days: 1))), 5000);
    expect(await repo.spent(now.add(const Duration(days: 1))), 0);
  });
  test(
    'deleting chat never resets usage or other timetable conversations',
    () async {
      await repo.reserve('a', now, 10000);
      final a = await repo.createChat('first', '课表1');
      final b = await repo.createChat('second', '课表2');
      await repo.addMessage(a, 'user', 'test');
      await repo.deleteChat(a);
      expect(await repo.spent(now), 10000);
      expect((await repo.chats('second')).single['id'], b);
    },
  );
}
