import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';
import 'package:ruqiclass_p0/p2_course_card.dart';
import 'package:ruqiclass_p0/p2_store.dart';

void main() {
  for (final title in ['演示·排序验证', '一门需要显示两行名称的很长的测试课程名称']) {
    testWidgets('320dp and double font separate title and time: $title', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = P2Store(
        openRepository: () => throw StateError('No database needed'),
      );
      addTearDown(store.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: P2OccurrenceCard(
                  store: store,
                  heroTag: 'synthetic',
                  occurrence: ResolvedOccurrence(
                    originId: 'test',
                    courseId: 'test',
                    title: title,
                    actualDate: CalendarDate(2026, 10, 5),
                    startMinute: 480,
                    endMinute: 525,
                    room: '测试教室',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final name = tester.getRect(find.text(title));
      final time = tester.getRect(find.text('08:00–08:45 · 测试教室'));
      expect(name.bottom + 7, lessThanOrEqualTo(time.top));
      expect(tester.takeException(), isNull);
    });
  }
}
