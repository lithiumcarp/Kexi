import 'models.dart';

bool isOptionalPeriod(PeriodSlot p) =>
    p.session == SchoolSession.earlyReading ||
    p.session == SchoolSession.eveningStudy;

/// Names are presentation; stable IDs and confirmed times remain authoritative.
List<PeriodSlot> canonicalPeriods(Iterable<PeriodSlot> input) {
  final sorted = [...input]..sort((a, b) => a.order.compareTo(b.order));
  var regular = 0;
  final counters = <SchoolSession, int>{};
  return [
    for (final p in sorted)
      PeriodSlot(
        id: p.id,
        startMinute: p.startMinute,
        endMinute: p.endMinute,
        order: p.order,
        session: p.session,
        label: isOptionalPeriod(p)
            ? '${p.session == SchoolSession.earlyReading ? '早读' : '晚自习'}${sorted.where((v) => v.session == p.session).length > 1 ? ' ${counters.update(p.session!, (n) => n + 1, ifAbsent: () => 1)}' : ''}'
            : '第 ${++regular} 节',
      ),
  ];
}
