import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';
import 'package:ruqiclass_p0/p2_course_card.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:ruqiclass_p0/r11/day_timeline.dart';

void main() {
  testWidgets('both times of a merged class remain visible at narrow widths', (
    t,
  ) async {
    final store = P2Store();
    addTearDown(store.dispose);
    final date = CalendarDate(2026, 11, 18);
    ResolvedOccurrence slot(String id, int start, int end) =>
        ResolvedOccurrence(
          originId: id,
          courseId: 'a',
          title: '形势与政策 1',
          room: '7号教学楼 B215',
          actualDate: date,
          startMinute: start,
          endMinute: end,
        );
    final items = [slot('1', 510, 550), slot('2', 560, 600)];
    for (final (width, scale) in [(390.0, 1.0), (280.0, 1.8)]) {
      await t.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: R11DayTimeline(
                  date: date,
                  items: items,
                  cardBuilder: (item, tag) => P2OccurrenceCard(
                    occurrence: item,
                    store: store,
                    heroTag: tag,
                    day: true,
                  ),
                  groupCardBuilder: (group, tag) => P2OccurrenceCard(
                    occurrence: group.first,
                    group: group,
                    store: store,
                    heroTag: tag,
                    day: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final first = find.text('08:30–09:10'), second = find.text('09:20–10:00');
      expect(first, findsOneWidget);
      expect(second, findsOneWidget);
      expect(t.getRect(first).bottom, lessThanOrEqualTo(t.getRect(second).top));
      expect(t.widget<Text>(second).overflow, isNot(TextOverflow.ellipsis));
      expect(t.takeException(), isNull);
    }
    await t.pumpWidget(const SizedBox.shrink());
  });
}
