import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';

void main() {
  group('term and school periods', () {
    test('teaching week uses the confirmed Monday, not the ISO week', () {
      final term = TeachingTerm(
        id: 'term-1',
        firstMonday: CalendarDate(2026, 9, 21),
        totalWeeks: 20,
      );

      expect(term.weekOf(CalendarDate(2026, 9, 21)), 1);
      expect(term.weekOf(CalendarDate(2026, 11, 23)), 10);
      expect(term.weekOf(CalendarDate(2026, 12, 7)), 12);
      expect(term.weekOf(CalendarDate(2026, 9, 20)), isNull);
      expect(term.mondayOfWeek(10), CalendarDate(2026, 11, 23));
    });

    test('generator uses 45 plus 10 only as editable initial values', () {
      final generated = generatePeriods(
        firstStartMinute: parseClock('08:00'),
        lessonMinutes: 45,
        breakMinutes: 10,
        count: 3,
      );

      expect(generated.map((period) => period.startMinute).toList(), [
        480,
        535,
        590,
      ]);
      expect(generated.map((period) => period.endMinute).toList(), [
        525,
        580,
        635,
      ]);
      final adjusted = PeriodSlot(
        id: 'period-5-6',
        label: '5–6',
        startMinute: parseClock('11:55'),
        endMinute: parseClock('12:35'),
        order: 3,
      );
      expect(adjusted.durationMinutes, 40);
      expect(formatClock(adjusted.endMinute), '12:35');
    });

    test('overlapping saved periods identify both affected slots', () {
      final overlaps = findPeriodOverlaps([
        PeriodSlot(
          id: 'a',
          label: '1',
          startMinute: 480,
          endMinute: 525,
          order: 0,
        ),
        PeriodSlot(
          id: 'b',
          label: '2',
          startMinute: 520,
          endMinute: 570,
          order: 1,
        ),
      ]);

      expect(overlaps, [('a', 'b')]);
    });
  });

  test('continuous, odd, even and discrete teaching weeks stay distinct', () {
    expect(WeekPattern.range(4, 11).contains(10), isTrue);
    expect(WeekPattern.range(4, 11).contains(12), isFalse);
    expect(WeekPattern.even(4, 18).contains(10), isTrue);
    expect(WeekPattern.even(4, 18).contains(11), isFalse);
    expect(WeekPattern.odd(5, 19).contains(11), isTrue);
    expect(WeekPattern.custom({2, 6, 11}).contains(11), isTrue);
    expect(WeekPattern.custom({2, 6, 11}).contains(10), isFalse);
  });

}
