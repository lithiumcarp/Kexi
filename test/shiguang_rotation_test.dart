import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/shiguang_quote.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/data/shiguang_quotes.dart';

const pool = [
  ShiguangQuote(id: 'a', text: '第一句', source: '作者一'),
  ShiguangQuote(id: 'b', text: '第二句', source: '作者二'),
  ShiguangQuote(id: 'c', text: '第三句', source: '作者三'),
];
void main() {
  QuoteRotation engine() => QuoteRotation(quotes: pool, random: Random(7));
  final monday = DateTime(2026, 10, 5, 9);
  test('game category remains 25 percent over many independent repeatable selections', () {
    final rotation = QuoteRotation(quotes: shiguangQuotes, random: Random(41));
    var value = const LocalPreferences(quoteCadence: QuoteCadence.appEntry);
    var games = 0;
    for (var i = 0; i < 10000; i++) {
      final previous = value.quoteId;
      value = rotation.update(value, monday, appEntry: true)!;
      expect(value.quoteId, isNot(previous));
      if (rotation.quoteFor(value.quoteId)!.game != null) games++;
      expect(value.quoteHistory.length, lessThanOrEqualTo(385));
    }
    // A fixed seed makes this repeatable; uniform sampling would produce ~30%.
    expect(games, inInclusiveRange(2400, 2600));
  });
  test('daily manual choice survives reopening until the next local date', () {
    final rotation = engine();
    final first = rotation.update(const LocalPreferences(), monday)!;
    final manual = rotation.update(first, monday, manual: true)!;
    expect(manual.quoteId, isNot(first.quoteId));
    final read = LocalPreferences.fromJson(manual.toJson());
    expect(
      rotation.update(read, DateTime(2026, 10, 5, 23, 59), appEntry: true),
      isNull,
    );
    expect(
      rotation.update(read, DateTime(2026, 10, 6))!.quoteId,
      isNot(manual.quoteId),
    );
  });
  test(
    'weekly selection changes on Monday across month and year boundaries',
    () {
      final rotation = engine();
      final first = rotation.update(
        const LocalPreferences(quoteCadence: QuoteCadence.weekly),
        DateTime(2026, 12, 31),
      )!;
      expect(
        rotation.update(first, DateTime(2027, 1, 3), appEntry: true),
        isNull,
      );
      expect(
        rotation.update(first, DateTime(2027, 1, 4))!.quoteId,
        isNot(first.quoteId),
      );
    },
  );
  test('app-entry mode does not rotate on clock updates or page rebuilds', () {
    final rotation = engine();
    final first = rotation.update(
      const LocalPreferences(quoteCadence: QuoteCadence.appEntry),
      monday,
      appEntry: true,
    )!;
    expect(rotation.update(first, DateTime(2026, 10, 7)), isNull);
    expect(
      rotation.update(first, monday, appEntry: true)!.quoteId,
      isNot(first.quoteId),
    );
    expect(
      rotation.update(
        first.copyWith(quotesEnabled: false),
        monday,
        appEntry: true,
        manual: true,
      ),
      isNull,
    );
  });
  test('discovery accumulates independently of repeatable selection', () {
    final rotation = engine();
    var value = const LocalPreferences();
    final seen = <String>{};
    for (var i = 0; i < 10; i++) {
      final previous = value.quoteId;
      value = rotation.update(
        value.copyWith(quoteCadence: QuoteCadence.appEntry),
        monday,
        appEntry: true,
      )!;
      expect(value.quoteId, isNot(previous));
      seen.add(value.quoteId!);
      expect(value.quoteHistory.toSet(), seen);
    }
    final last = value.quoteId;
    value = rotation.update(value, monday, manual: true)!;
    expect(value.quoteId, isNot(last));
    expect(value.quoteHistory.length, lessThanOrEqualTo(pool.length));
    expect(
      value.quoteAppearances.values.fold<int>(0, (sum, value) => sum + value),
      11,
    );
    expect(
      rotation.update(const LocalPreferences(quoteId: 'removed'), monday),
      isNotNull,
    );
  });
}
