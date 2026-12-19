import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_grid.dart';

void main() {
  testWidgets('all seven day bands align, span the grid and preserve taps', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final monday = CalendarDate(2026, 9, 28);
    final schedule = ScheduleSnapshot(
      term: TeachingTerm(id: 'term', firstMonday: monday, totalWeeks: 2),
      periods: [
        PeriodSlot(
          id: 'p1',
          label: '第 1 节',
          startMinute: 480,
          endMinute: 525,
          order: 0,
        ),
        PeriodSlot(
          id: 'p2',
          label: '第 2 节',
          startMinute: 540,
          endMinute: 585,
          order: 1,
        ),
      ],
      courses: [Course(id: 'c', fullName: '测试课', colorValue: 0xFFE8F5EE)],
      rules: [
        for (var day = 1; day <= 7; day++)
          MeetingRule(
            id: 'r$day',
            courseId: 'c',
            weekday: day,
            slotId: 'p1',
            weeks: WeekPattern.range(1, 2),
          ),
      ],
    );
    var tappedDay = 0;
    var openedCard = '';
    for (var day = 1; day <= 7; day++) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: P2WeekGrid(
                schedule: schedule,
                week: 1,
                today: monday.addDays(day - 1),
                onEmptyCell: (weekday, _) => tappedDay = weekday,
                cardBuilder: (item, tag) => GestureDetector(
                  key: Key(tag),
                  onTap: () => openedCard = item.originId,
                  child: Container(height: 78, color: const Color(0xFFE8F5EE)),
                ),
              ),
            ),
          ),
        ),
      );
      final band = tester.getRect(find.byKey(Key('p2-today-column-$day')));
      final header = tester.getRect(find.byKey(Key('p2-day-$day')));
      final lastCell = tester.getRect(find.byKey(Key('p2-empty-$day-p2')));
      expect(band.center.dx, closeTo(header.center.dx, 0.01));
      expect(band.left, greaterThanOrEqualTo(header.left));
      expect(band.right, lessThanOrEqualTo(header.right));
      expect(band.top, lessThanOrEqualTo(header.top));
      expect(band.bottom, greaterThanOrEqualTo(lastCell.bottom));
      expect(band.height, greaterThan(header.height + lastCell.height));
      expect(find.byKey(Key('p2-today-header-$day')), findsOneWidget);
      await tester.tap(find.byKey(Key('p2-empty-$day-p2')));
      expect(tappedDay, day);
      final origin = 'r$day@${monday.addDays(day - 1).iso}';
      await tester.tap(find.byKey(Key('grid-$origin')));
      expect(openedCard, origin);
      expect(tester.takeException(), isNull);
    }
  });
}
