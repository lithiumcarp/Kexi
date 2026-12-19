import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';
import 'package:ruqiclass_p0/p2_home_state.dart';

void main() {
  final item = ResolvedOccurrence(
    originId: 'a',
    courseId: 'c',
    title: '合成',
    actualDate: CalendarDate(2026, 10, 12),
    startMinute: 540,
    endMinute: 585,
  );
  test('current begins at start and ends at end, including exact boundary', () {
    expect(
      p2TodayStatus(item, DateTime(2026, 10, 12, 8, 59, 59)),
      P2TodayStatus.upcoming,
    );
    expect(
      p2TodayStatus(item, DateTime(2026, 10, 12, 9)),
      P2TodayStatus.current,
    );
    expect(
      p2TodayStatus(item, DateTime(2026, 10, 12, 9, 44, 59)),
      P2TodayStatus.current,
    );
    expect(
      p2TodayStatus(item, DateTime(2026, 10, 12, 9, 45)),
      P2TodayStatus.ended,
    );
  });
  test('active course always takes precedence over empty horizon', () {
    expect(
      p2FeaturedWithin36Hours(
        CurrentNext(item, null),
        DateTime(2026, 10, 12, 9, 10),
      ),
      item,
    );
  });
  test('no future course returns empty', () {
    expect(
      p2FeaturedWithin36Hours(
        const CurrentNext(null, null),
        DateTime(2026, 10, 12),
      ),
      isNull,
    );
  });
  test(
    '36-hour horizon includes its boundary and excludes the next second',
    () {
      final future = ResolvedOccurrence(
        originId: '36',
        courseId: 'c',
        title: '合成',
        actualDate: CalendarDate(2026, 10, 14),
        startMinute: 540,
        endMinute: 585,
      );
      expect(
        p2FeaturedWithin36Hours(
          CurrentNext(null, future),
          DateTime(2026, 10, 12, 20, 59, 59),
        ),
        isNull,
      );
      expect(
        p2FeaturedWithin36Hours(
          CurrentNext(null, future),
          DateTime(2026, 10, 12, 21),
        ),
        future,
      );
      expect(
        p2NextHomeChange([future], DateTime(2026, 10, 12, 20)),
        DateTime(2026, 10, 12, 21),
      );
    },
  );
  test('foreground timer wakes at the nearest start/end without polling', () {
    expect(
      p2NextHomeChange([item], DateTime(2026, 10, 12, 8)),
      DateTime(2026, 10, 12, 9),
    );
    expect(
      p2NextHomeChange([item], DateTime(2026, 10, 12, 9, 10)),
      DateTime(2026, 10, 12, 9, 45),
    );
    expect(
      p2NextHomeChange([item], DateTime(2026, 10, 12, 9, 45)),
      DateTime(2026, 10, 12, 12),
    );
  });
  test('timer wakes at exact 36 hour threshold', () {
    final future = ResolvedOccurrence(
      originId: 'f',
      courseId: 'c',
      title: '合成',
      actualDate: CalendarDate(2026, 10, 14),
      startMinute: 540,
      endMinute: 585,
    );
    expect(
      p2NextHomeChange([future], DateTime(2026, 10, 12, 20)),
      DateTime(2026, 10, 12, 21),
    );
  });
  test('end of day 24:00 resolves to next midnight', () {
    final late = ResolvedOccurrence(
      originId: 'n',
      courseId: 'c',
      title: '合成',
      actualDate: CalendarDate(2026, 10, 12),
      startMinute: 1410,
      endMinute: 1440,
    );
    expect(
      p2TodayStatus(late, DateTime(2026, 10, 12, 23, 59)),
      P2TodayStatus.current,
    );
    expect(p2TodayStatus(late, DateTime(2026, 10, 13)), P2TodayStatus.ended);
  });
}
