import 'dart:math';

import '../local_preferences.dart';
import 'calendar.dart';

class ShiguangQuote {
  const ShiguangQuote({
    required this.id,
    required this.text,
    required this.source,
    this.category = '',
    this.game,
  });
  final String id, text, source, category;
  final String? game;
  String get attribution => game == null ? source : '$game · $source';
}

class QuoteRotation {
  QuoteRotation({
    required this.quotes,
    Random? random,
    this.homeExcluded = const {},
  }) : _random = random ?? Random();
  final List<ShiguangQuote> quotes;

  /// Kept in the library and history, but never drawn for the home card.
  final Set<String> homeExcluded;
  final Random _random;
  ShiguangQuote? quoteFor(String? id) {
    for (final quote in quotes) {
      if (quote.id == id) return quote;
    }
    return null;
  }

  LocalPreferences? update(
    LocalPreferences current,
    DateTime now, {
    bool appEntry = false,
    bool manual = false,
  }) {
    if (!current.quotesEnabled || quotes.isEmpty) return null;
    final today = CalendarDate(now.year, now.month, now.day);
    if (manual &&
        !current.quoteLimitDisabled &&
        current.quoteManualRemaining(now) <= 0) {
      throw StateError('今天已换过 10 句，将在本地时间 00:00 恢复。');
    }
    final period = switch (current.quoteCadence) {
      QuoteCadence.daily => 'daily:${today.iso}',
      QuoteCadence.halfDay =>
        'halfDay:${today.iso}:${now.hour < 12 ? 'am' : 'pm'}',
      QuoteCadence.weekly => 'weekly:${today.addDays(1 - today.weekday).iso}',
      QuoteCadence.appEntry => 'entry',
    };
    final existing = quoteFor(current.quoteId);
    if (!manual &&
        existing != null &&
        current.quotePeriod == period &&
        !(current.quoteCadence == QuoteCadence.appEntry && appEntry)) {
      return null;
    }
    final ids = quotes.map((q) => q.id).toSet();
    final counts = <String, int>{
      for (final entry in current.quoteAppearances.entries)
        if (ids.contains(entry.key)) entry.key: entry.value,
    };
    final legacy = current.quoteLegacyIds.where(ids.contains).toSet();
    final history = {
      ...current.quoteHistory.where(ids.contains),
      ...counts.keys,
    }.toList();
    if (existing != null && !history.contains(existing.id)) {
      history.add(existing.id);
    }
    for (final id in history) {
      if (!counts.containsKey(id)) {
        counts[id] = 1;
        legacy.add(id);
      }
    }
    // Discovery never affects probability. Keep the agreed category weighting,
    // and only exclude the current sentence so a requested swap visibly swaps.
    final muted = current.quoteMutedCategories.toSet();
    var pool = quotes
        .where(
          (q) =>
              !homeExcluded.contains(q.id) &&
              !muted.contains(q.game != null ? '游戏文学精选' : q.category),
        )
        .toList();
    if (pool.isEmpty) {
      pool = quotes.where((q) => !homeExcluded.contains(q.id)).toList();
    }
    final games = pool.where((q) => q.game != null).toList();
    final other = pool.where((q) => q.game == null).toList();
    var category = _random.nextDouble() < .25 ? games : other;
    if (category.isEmpty) category = games.isEmpty ? other : games;
    var available = category.where((q) => q.id != existing?.id).toList();
    if (available.isEmpty) {
      available = pool.where((q) => q.id != existing?.id).toList();
    }
    if (available.isEmpty) return null;
    final selected = available[_random.nextInt(available.length)];
    counts[selected.id] = ((counts[selected.id] ?? 0) + 1).clamp(1, 1000000000);
    history.remove(selected.id);
    history.add(selected.id);
    return current.copyWith(
      quoteId: selected.id,
      quotePeriod: period,
      quoteHistory: List.unmodifiable(history),
      quoteAppearances: Map.unmodifiable(counts),
      quoteLegacyIds: List.unmodifiable(legacy),
      quoteManualDate: manual ? today.iso : current.quoteManualDate,
      quoteManualCount: manual
          ? ((current.quoteManualDate == today.iso
                        ? current.quoteManualCount
                        : 0) +
                    1)
                .clamp(0, LocalPreferences.quoteManualLimit)
          : current.quoteManualCount,
    );
  }
}
