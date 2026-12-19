import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/data/shiguang_quotes.dart';
import 'package:ruqiclass_p0/domain/shiguang_quote.dart';
import 'package:ruqiclass_p0/local_preferences.dart';

void main() {
  final now = DateTime(2026, 10, 5, 10);
  LocalPreferences configured({
    required bool unlocked,
    required bool unlimited,
  }) => LocalPreferences.fromJson({
    ...const LocalPreferences().toJson(),
    'developerMode': unlocked,
    'unlimitedQuoteChanges': unlimited,
    'quoteManualDate': '2026-10-05',
    'quoteManualCount': 10,
  });
  test(
    'old preferences keep developer mode and unlimited changes disabled',
    () {
      final old = const LocalPreferences().toJson()
        ..remove('developerMode')
        ..remove('unlimitedQuoteChanges');
      final restored = LocalPreferences.fromJson(old).toJson();
      expect(restored['developerMode'], false);
      expect(restored['unlimitedQuoteChanges'], false);
    },
  );
  test('unlimited changes require the hidden mode to be unlocked', () {
    final rotation = QuoteRotation(quotes: shiguangQuotes, random: Random(19));
    expect(
      () => rotation.update(
        configured(unlocked: false, unlimited: true),
        now,
        manual: true,
      ),
      throwsStateError,
    );
  });
  test(
    'unlimited switching preserves capped usage for restoring normal mode',
    () {
      final rotation = QuoteRotation(
        quotes: shiguangQuotes,
        random: Random(19),
      );
      var prefs = configured(unlocked: true, unlimited: true);
      for (var i = 0; i < 30; i++) {
        final previous = prefs.quoteId;
        prefs = rotation.update(prefs, now, manual: true)!;
        expect(prefs.quoteId, isNot(previous));
        prefs.validate();
      }
      prefs = LocalPreferences.fromJson(prefs.toJson());
      expect(prefs.toJson()['developerMode'], true);
      expect(prefs.toJson()['unlimitedQuoteChanges'], true);
      expect(prefs.quoteManualCount, 10);
      final normal = LocalPreferences.fromJson({
        ...prefs.toJson(),
        'unlimitedQuoteChanges': false,
      });
      expect(
        () => rotation.update(normal, now, manual: true),
        throwsStateError,
      );
      expect(
        rotation
            .update(normal, DateTime(2026, 10, 6), manual: true)!
            .quoteManualCount,
        1,
      );
    },
  );
}
