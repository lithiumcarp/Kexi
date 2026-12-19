import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_course_card.dart';
import 'package:ruqiclass_p0/p2_grid.dart';
import 'package:ruqiclass_p0/p2_store.dart';

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'seven columns keep course title, room and next row separate at scale $scale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = P2Store(
          openRepository: () => throw StateError('No DB in visual fixture'),
        );
        addTearDown(store.dispose);
        final monday = CalendarDate(2026, 10, 5);
        const title = '跨学院课程设计与专题实践';
        final schedule = ScheduleSnapshot(
          term: TeachingTerm(id: 't', firstMonday: monday, totalWeeks: 20),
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
              startMinute: 535,
              endMinute: 580,
              order: 1,
            ),
          ],
          courses: [Course(id: 'c', fullName: title, room: '教学楼 A203')],
          rules: [
            MeetingRule(
              id: 'r',
              courseId: 'c',
              weekday: 1,
              slotId: 'p1',
              weeks: WeekPattern.range(1, 20),
            ),
          ],
        );
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: P2WeekGrid(
                    schedule: schedule,
                    week: 1,
                    today: monday,
                    onEmptyCell: (_, _) {},
                    cardBuilder: (item, tag) => P2OccurrenceCard(
                      key: Key(tag),
                      store: store,
                      occurrence: item,
                      heroTag: tag,
                      grid: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final card = find.byKey(const Key('grid-r@2026-10-05'));
        final room = find.text('教学楼 A203');
        expect(room, findsOneWidget);
        if (scale == 2) {
          expect(tester.widget<Text>(find.text(title)).maxLines, 8);
          expect(find.text('一'), findsOneWidget);
          expect(find.text('二'), findsOneWidget);
        }
        expect(find.text('节次'), findsOneWidget);
        expect(find.text('08:00 - 08:45'), findsOneWidget);
        // Two-digit dates must remain one visual line in the fixed seven columns.
        expect(
          tester.getRect(find.text('10')).height,
          lessThanOrEqualTo(tester.getRect(find.text('9')).height + .1),
        );
        expect(
          tester.getRect(find.text('11')).height,
          lessThanOrEqualTo(tester.getRect(find.text('9')).height + .1),
        );
        expect(
          tester.getRect(find.text(title)).bottom + 4,
          lessThanOrEqualTo(tester.getRect(room).top),
        );
        expect(
          tester.getRect(room).bottom,
          lessThan(tester.getRect(card).bottom),
        );
        expect(
          tester.getRect(find.byKey(const Key('p2-empty-1-p2'))).top,
          greaterThanOrEqualTo(tester.getRect(card).bottom),
        );
        for (var day = 1; day <= 7; day++) {
          expect(find.byKey(Key('p2-day-$day')), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
