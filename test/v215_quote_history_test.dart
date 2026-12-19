import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/shiguang_quote.dart';
import 'package:ruqiclass_p0/local_preferences.dart';

const quotes = [
  ShiguangQuote(id: 'a', text: '甲', source: '甲作者'),
  ShiguangQuote(id: 'b', text: '乙', source: '乙作者'),
  ShiguangQuote(id: 'c', text: '丙', source: '丙作者'),
];

class FirstChoice implements Random {
  @override
  bool nextBool() => false;
  @override
  double nextDouble() => .9;
  @override
  int nextInt(int max) => 0;
}

void main() {
  final now = DateTime(2026, 10, 8);
  test(
    'seen sentences remain equally eligible before all sentences unlock',
    () {
      final rotation = QuoteRotation(quotes: quotes, random: Random(17));
      final input = LocalPreferences(
        quoteId: 'a',
        quoteHistory: ['a', 'b'],
        quoteCadence: QuoteCadence.appEntry,
      );
      var seenAgain = 0;
      for (var i = 0; i < 2000; i++) {
        final next = rotation.update(input, now, appEntry: true)!;
        if (next.quoteId == 'b') seenAgain++;
        expect(next.quoteId, isNot('a'));
      }
      expect(seenAgain, inInclusiveRange(900, 1100));
    },
  );
  test('repeat increases count without increasing unlocked sentence total', () {
    final rotation = QuoteRotation(quotes: quotes, random: FirstChoice());
    var value = rotation.update(const LocalPreferences(), now)!;
    value = rotation.update(value, now, manual: true)!;
    value = rotation.update(value, now, manual: true)!;
    expect(value.quoteId, 'a');
    expect(value.toJson()['quoteAppearances'], {'a': 2, 'b': 1});
    expect(value.quoteHistory.toSet(), {'a', 'b'});
    final read = LocalPreferences.fromJson(value.toJson());
    expect(read.toJson()['quoteAppearances'], {'a': 2, 'b': 1});
    expect(rotation.update(read, now, appEntry: true), isNull);
  });
  test('legacy cycles preserve known unlocks and only lower-bound counts', () {
    final old =
        const LocalPreferences(
            quoteId: 'a',
            quoteHistory: ['b', 'b', 'removed'],
          ).toJson()
          ..remove('quoteAppearances')
          ..remove('quoteLegacyIds');
    final read = LocalPreferences.fromJson(old);
    expect(read.toJson()['quoteAppearances'], {'b': 1, 'removed': 1, 'a': 1});
    expect((read.toJson()['quoteLegacyIds'] as List).toSet(), {
      'a',
      'b',
      'removed',
    });
  });
}
