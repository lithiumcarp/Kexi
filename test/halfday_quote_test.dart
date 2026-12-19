import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/data/shiguang_quotes.dart';
import 'package:ruqiclass_p0/domain/shiguang_quote.dart';
import 'package:ruqiclass_p0/local_preferences.dart';

void main() {
  QuoteRotation engine() =>
      QuoteRotation(quotes: shiguangQuotes, random: Random(17));
  test('half day changes exactly at local noon and next midnight', () {
    final cadence = QuoteCadence.values.byName('halfDay');
    final rotation = engine();
    final am = rotation.update(
      LocalPreferences(quoteCadence: cadence),
      DateTime(2026, 10, 5, 0),
    )!;
    expect(rotation.update(am, DateTime(2026, 10, 5, 11, 59, 59)), isNull);
    final pm = rotation.update(am, DateTime(2026, 10, 5, 12))!;
    expect(pm.quoteId, isNot(am.quoteId));
    expect(rotation.update(pm, DateTime(2026, 10, 5, 23, 59, 59)), isNull);
    expect(
      rotation.update(pm, DateTime(2026, 10, 6))!.quoteId,
      isNot(pm.quoteId),
    );
  });
  test('ten successful manual choices, cap survives restart, midnight restores quota', () {
    final rotation = engine();
    final now = DateTime(2026, 10, 5, 10);
    var prefs = rotation.update(const LocalPreferences(), now)!;
    for (var i = 0; i < 10; i++) {
      prefs = rotation.update(prefs, now, manual: true)!;
    }
    prefs = LocalPreferences.fromJson(prefs.toJson());
    expect(prefs.toJson()['quoteManualCount'], 10);
    expect(() => rotation.update(prefs, now, manual: true), throwsStateError);
    final next = rotation.update(prefs, DateTime(2026, 10, 6), manual: true)!;
    expect(next.toJson()['quoteManualCount'], 1);
    expect(next.toJson()['quoteManualDate'], '2026-10-06');
  });
  test('history beyond 165 is retained and original IDs still exist', () {
    final prefs = LocalPreferences(
      quoteHistory: List.generate(205, (i) => 'q${i + 1}'),
    );
    expect(LocalPreferences.fromJson(prefs.toJson()).quoteHistory.length, 205);
    expect(shiguangQuotes.length, greaterThan(165));
    expect(shiguangQuotes.first.id, 'q001');
    expect(shiguangQuotes.first.text, '逝者如斯夫，不舍昼夜。');
  });
}
