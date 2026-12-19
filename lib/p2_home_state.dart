import 'domain/occurrence_resolver.dart';

DateTime p2OccurrenceStart(ResolvedOccurrence item) => DateTime(
  item.actualDate.year,
  item.actualDate.month,
  item.actualDate.day,
  0,
  item.startMinute,
);

DateTime p2OccurrenceEnd(ResolvedOccurrence item) => DateTime(
  item.actualDate.year,
  item.actualDate.month,
  item.actualDate.day,
  0,
  item.endMinute,
);

ResolvedOccurrence? p2FeaturedWithin36Hours(CurrentNext state, DateTime now) {
  if (state.current != null) return state.current;
  final next = state.next;
  if (next == null) return null;
  return p2OccurrenceStart(next).difference(now) <= const Duration(hours: 36)
      ? next
      : null;
}

enum P2TodayStatus { ended, current, upcoming }

P2TodayStatus p2TodayStatus(ResolvedOccurrence item, DateTime now) {
  if (!now.isBefore(p2OccurrenceEnd(item))) return P2TodayStatus.ended;
  if (!now.isBefore(p2OccurrenceStart(item))) return P2TodayStatus.current;
  return P2TodayStatus.upcoming;
}

/// Wake once at the next visible change, rather than polling every frame/minute.
DateTime p2NextHomeChange(List<ResolvedOccurrence> items, DateTime now) {
  var next = now.hour < 12
      ? DateTime(now.year, now.month, now.day, 12)
      : DateTime(now.year, now.month, now.day + 1);
  for (final item in items) {
    final start = p2OccurrenceStart(item);
    for (final candidate in [
      start,
      p2OccurrenceEnd(item),
      start.subtract(const Duration(hours: 36)),
    ]) {
      if (candidate.isAfter(now) && candidate.isBefore(next)) next = candidate;
    }
  }
  return next;
}
