import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_trusted_clock.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  test(
    'HTTPS time ignores wall clock; elapsed anchor includes suspend',
    () async {
      var elapsed = 1000;
      final hosts = <String>[];
      final clock = AiNetworkClock(
        elapsed: () async => elapsed,
        fetch: (uri) async {
          hosts.add(uri.host);
          return const AiTimeResponse('Thu, 15 Oct 2026 11:00:00 GMT');
        },
      );
      expect(clock.now, isNull);
      expect(await clock.synchronize(), DateTime.utc(2026, 10, 15, 11));
      elapsed += 3600000;
      await clock.refresh();
      expect(
        clock.now!.difference(DateTime.utc(2026, 10, 15, 12)).inSeconds,
        0,
      );
      expect(hosts, ['www.baidu.com']);
      elapsed = 5;
      await clock.refresh();
      expect(clock.now, isNull);
    },
  );
  test(
    'cached/malformed dates fall back, failures never use local time',
    () async {
      final hosts = <String>[];
      final clock = AiNetworkClock(
        elapsed: () async => 100,
        fetch: (uri) async {
          hosts.add(uri.host);
          if (hosts.length == 1) {
            return const AiTimeResponse(
              'Thu, 15 Oct 2026 11:00:00 GMT',
              age: '60',
            );
          }
          return const AiTimeResponse('not-a-date');
        },
      );
      await expectLater(clock.synchronize(), throwsA(isA<AiTimeException>()));
      expect(hosts, ['www.baidu.com', 'www.qq.com']);
      expect(clock.now, isNull);
    },
  );
  test('concurrent send checks share one calibration', () async {
    final gate = Completer<AiTimeResponse>();
    var calls = 0;
    final clock = AiNetworkClock(
      elapsed: () async => 100,
      fetch: (_) {
        calls++;
        return gate.future;
      },
    );
    final a = clock.synchronize(), b = clock.synchronize();
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1);
    gate.complete(const AiTimeResponse('Thu, 15 Oct 2026 11:00:00 GMT'));
    expect(await a, await b);
  });
  test(
    'display cannot advance ledger and legacy future spending is preserved',
    () async {
      final repo = await AiRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      addTearDown(repo.close);
      final real = DateTime.utc(2026, 10, 15, 11);
      await repo.reserve('old-future', DateTime.utc(2036), 123456);
      final prior = await repo.db.query('settings');
      await repo.quota(DateTime.utc(2040), advance: false);
      expect(await repo.db.query('settings'), prior);
      await repo.acceptTrustedTime(real);
      expect((await repo.quota(real)).daySpent, 123456);
      expect((await repo.db.query('requests')).single['day'], '2026-10-15');
      await repo.acceptTrustedTime(real.add(const Duration(days: 1)));
      expect((await repo.quota(real.add(const Duration(days: 1)))).daySpent, 0);
      expect(
        (await repo.quota(real.add(const Duration(days: 1)))).weekSpent,
        123456,
      );
      await expectLater(repo.acceptTrustedTime(real), throwsStateError);
      expect((await repo.db.query('requests')).length, 1);
    },
  );
  test('DeepSeek rates use cached tokens once and reported total once', () {
    final usage = AiUsage.fromJson({
      'prompt_tokens': 1000,
      'completion_tokens': 100,
      'total_tokens': 1100,
      'prompt_tokens_details': {
        'cached_tokens': 200,
        'created_cache_tokens': 100,
      },
    }, prices: aiDeepSeekPrices)!;
    expect(usage.costNanos, 800 * 350 + 200 * 20 + 100 * 2000);
    expect(usage.tokens, 1100);
  });
}
