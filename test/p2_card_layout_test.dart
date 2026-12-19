import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';
import 'package:ruqiclass_p0/p2_course_card.dart';

void main() {
  const longTitle = '跨学院专题实验与论文写作综合训练：复杂课程名称验证与后续排课讨论';
  final occurrence = ResolvedOccurrence(
    originId: 'rule@2026-09-21',
    courseId: 'course',
    ruleId: 'rule',
    title: longTitle,
    actualDate: CalendarDate(2026, 9, 21),
    startMinute: 480,
    endMinute: 525,
  );

  testWidgets('long title stays above detail metadata on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox.expand(
            child: P2CourseSurface(occurrence: occurrence, progress: 1),
          ),
        ),
      ),
    );

    final title = tester.getRect(find.text(longTitle));
    final metadata = tester.getRect(find.textContaining('2026-09-21'));
    expect(title.bottom, lessThan(metadata.top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('grid title does not jump when Hero flight crosses 120dp', (
    tester,
  ) async {
    Future<double> titleLeft(double width) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                height: 220,
                child: P2CourseSurface(
                  occurrence: occurrence,
                  progress: 0.5,
                  grid: true,
                ),
              ),
            ),
          ),
        ),
      );
      return tester.getRect(find.text(longTitle)).left;
    }

    final before = await titleLeft(119);
    final after = await titleLeft(121);
    expect((after - before).abs(), lessThan(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'large text title is measured with the same scaling as painted text',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: Scaffold(
              body: SizedBox.expand(
                child: P2CourseSurface(occurrence: occurrence, progress: 1),
              ),
            ),
          ),
        ),
      );
      expect(
        tester.getRect(find.text(longTitle)).bottom,
        lessThan(tester.getRect(find.textContaining('2026-09-21')).top),
      );
    },
  );

  testWidgets(
    'settled detail can scroll its metadata above the reserved action area',
    (tester) async {
      tester.view.physicalSize = const Size(360, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: Scaffold(
              body: SizedBox.expand(
                child: P2CourseSurface(
                  occurrence: ResolvedOccurrence(
                    originId: 'r',
                    courseId: 'c',
                    title: longTitle,
                    actualDate: CalendarDate(2026, 9, 21),
                    startMinute: 480,
                    endMinute: 525,
                    teacher: '合成教师',
                    room: '测试教室',
                  ),
                  progress: 1,
                  onClose: () {},
                ),
              ),
            ),
          ),
        ),
      );
      final viewport = find.byType(SingleChildScrollView);
      expect(viewport, findsOneWidget);
      await tester.ensureVisible(find.text('教师  合成教师'));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.text('教师  合成教师')).bottom,
        lessThanOrEqualTo(tester.getRect(viewport).bottom + 0.1),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
