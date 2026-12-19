import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';

void main() {
  sqfliteFfiInit();
  test('Sol three effort labels and tier prices match user pricing', () {
    expect(aiModel, 'gpt-6.1-sol');
    expect(AiEffort.values.map((e) => e.label), ['快速', '思考', '深度']);
    final prices = const AiConnection.builtIn(AiBuiltInModel.sol).prices;
    expect(
      AiUsage.fromJson({
        'prompt_tokens': 22,
        'completion_tokens': 5,
      }, prices: prices)!.costNanos,
      23500,
    );
    expect(
      AiUsage.fromJson({
        'prompt_tokens': 272001,
        'completion_tokens': 100,
      }, prices: prices)!.costNanos,
      272001 * 1000 + 100 * 3750,
    );
    expect(
      AiUsage.fromJson({
        'prompt_tokens': 1000,
        'completion_tokens': 100,
        'prompt_tokens_details': {'cached_tokens': 200},
      }, prices: prices)!.costNanos,
      655000,
    );
  });
  test('day and Monday-week countdown derive from absolute current clock', () {
    final c = AiQuotaClock(DateTime.utc(2026, 10, 18, 15, 59));
    expect(c.dailyText, '1 分钟');
    expect(c.weeklyText, '1 分钟');
    final m = AiQuotaClock(DateTime.utc(2026, 10, 18, 16));
    expect(m.dailyText, '24 小时 0 分钟');
    expect(m.weeklyText, '7 天 0 小时 0 分钟');
    expect(aiWeekStart('2026-01-01'), '2025-12-29');
    expect(aiBudgetNanos, 250000000);
    expect(aiWeeklyBudgetNanos, 1100000000);
  });
  test('weekly reservation survives daily reset, rejects overspend atomically and resets Monday', () async {
    final r = await AiRepository.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    addTearDown(r.close);
    final monday = DateTime.utc(2026, 10, 11, 16);
    for (var i = 0; i < 4; i++) {
      await r.reserve('r$i', monday.add(Duration(days: i)), 250000000);
    }
    final fri = monday.add(const Duration(days: 4));
    final q = await r.quota(fri);
    expect(q.daySpent, 0);
    expect(q.weekSpent, 1000000000);
    await expectLater(r.reserve('overflow', fri, 100000001), throwsStateError);
    await r.reserve('last', fri, 100000000);
    await expectLater(r.reserve('overflow2', fri, 1), throwsStateError);
    expect(
      (await r.quota(monday.add(const Duration(days: 6)))).weekSpent,
      1100000000,
    );
    expect((await r.quota(monday.add(const Duration(days: 7)))).weekSpent, 0);
  });
  test(
    'legacy rows, late settlement and clock rollback preserve weekly ledger',
    () async {
      final r = await AiRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      addTearDown(r.close);
      await r.db.insert('requests', {
        'id': 'legacy',
        'day': '2026-10-12',
        'reserved': 8000000,
      });
      final tue = DateTime.utc(2026, 10, 12, 16);
      expect((await r.quota(tue)).weekSpent, 8000000);
      await r.settle('legacy', const AiUsage(4000000, 27));
      expect((await r.quota(tue)).weekSpent, 4000000);
      await r.reserve('today', tue, 1000000);
      final rollback = await r.quota(tue.subtract(const Duration(days: 8)));
      expect(rollback.weekSpent, 5000000);
      expect(rollback.daySpent, 1000000);
    },
  );
  test('rollback reset countdown agrees with persisted ledger day', () {
    final c = AiQuotaClock(
      DateTime.utc(2026, 10, 11, 16),
      effectiveDay: '2026-10-13',
    );
    expect(c.dailyText, '48 小时 0 分钟');
    expect(c.weeklyText, '7 天 0 小时 0 分钟');
  });
}
