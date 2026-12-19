import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/course_hero.dart';
import 'package:ruqiclass_p0/main.dart';

void main() {
  testWidgets('floating navigation stays at the same bottom position on My', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const TimetableP0App());
    final nav = find.byKey(const ValueKey('nav-2'));
    final homeBottom = tester.getBottomRight(nav).dy;

    await tester.tap(nav);
    await tester.pumpAndSettle();
    final myBottom = tester.getBottomRight(nav).dy;

    expect(myBottom, closeTo(homeBottom, 1));
  });

  testWidgets('tab content enters from the selected navigation direction', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const TimetableP0App());
    await tester.tap(find.byKey(const ValueKey('nav-week')));
    await tester.pump();
    final weekTitle = find.text('一周，一眼看清');
    final enteringX = tester.getTopLeft(weekTitle).dx;
    await tester.pump(const Duration(milliseconds: 300));
    final settledX = tester.getTopLeft(weekTitle).dx;
    expect(enteringX, greaterThan(settledX + 5));

    await tester.tap(find.byKey(const ValueKey('nav-0')));
    await tester.pump();
    final homeTitle = find.text('把每一天，安排得刚好');
    final returningX = tester.getTopLeft(homeTitle).dx;
    await tester.pump(const Duration(milliseconds: 300));
    expect(returningX, lessThan(tester.getTopLeft(homeTitle).dx - 5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching tabs never leaves the outgoing page underneath', (
    tester,
  ) async {
    await tester.pumpWidget(const TimetableP0App());
    await tester.tap(find.byKey(const ValueKey('nav-week')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    expect(find.text('一周，一眼看清'), findsOneWidget);
    expect(find.text('把每一天，安排得刚好'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('nav-2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('P0 技术实验'), findsOneWidget);
    expect(find.text('一周，一眼看清'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the floating navigation highlight travels between tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const TimetableP0App());
    final highlight = find.byKey(const ValueKey('nav-indicator'));
    final homeX = tester.getTopLeft(highlight).dx;

    await tester.tap(find.byKey(const ValueKey('nav-week')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final middleX = tester.getTopLeft(highlight).dx;
    await tester.pumpAndSettle();
    final weekX = tester.getTopLeft(highlight).dx;

    expect(middleX, greaterThan(homeX + 5));
    expect(middleX, lessThan(weekX - 5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('returning to Home restores its previous scroll position', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const TimetableP0App());
    final homeTitle = find.text('把每一天，安排得刚好');
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -350),
    );
    await tester.pumpAndSettle();
    final priorY = tester.getTopLeft(homeTitle).dy;

    await tester.tap(find.byKey(const ValueKey('nav-week')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-0')));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(homeTitle).dy, closeTo(priorY, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('rapid tab changes leave one active page and a working card', (
    tester,
  ) async {
    await tester.pumpWidget(const TimetableP0App());

    await tester.tap(find.byKey(const ValueKey('nav-week')));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.byKey(const ValueKey('nav-2')));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.byKey(const ValueKey('nav-0')));
    await tester.pumpAndSettle();

    expect(find.text('把每一天，安排得刚好'), findsOneWidget);
    expect(find.text('一周，一眼看清'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('featured-course')));
    await tester.pumpAndSettle();
    expect(find.byType(CourseDetailPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the featured course makes one subtle entrance on first load', (
    tester,
  ) async {
    await tester.pumpWidget(const TimetableP0App());
    final featured = find.byKey(const ValueKey('featured-course'));
    final enteringY = tester.getTopLeft(featured).dy;
    await tester.pump(const Duration(milliseconds: 350));
    final settledY = tester.getTopLeft(featured).dy;
    expect(enteringY, greaterThan(settledY + 3));

    await tester.tap(find.byKey(const ValueKey('nav-week')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-0')));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(featured).dy, closeTo(settledY, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion changes tabs and highlight immediately', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(const TimetableP0App());
    final highlight = find.byKey(const ValueKey('nav-indicator'));
    final homeX = tester.getTopLeft(highlight).dx;
    await tester.tap(find.byKey(const ValueKey('nav-week')));
    await tester.pump();

    expect(tester.getTopLeft(highlight).dx, greaterThan(homeX + 50));
    expect(find.text('把每一天，安排得刚好'), findsNothing);
    expect(find.text('一周，一眼看清'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home and seven day grid stay usable at 360 dp', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const TimetableP0App());
    expect(find.text('P0 演示数据'), findsWidgets);
    expect(find.byKey(const ValueKey('nav-home-selected')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('nav-week')));
    await tester.pumpAndSettle();
    for (var day = 0; day < 7; day++) {
      expect(find.byKey(ValueKey('day-$day')), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('the tapped card flies to detail and returns on system back', (
    tester,
  ) async {
    await tester.pumpWidget(const TimetableP0App());
    final source = find.byKey(const ValueKey('featured-course'));
    expect(source, findsOneWidget);

    await tester.tap(source);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byKey(const ValueKey('course-flight-surface')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpAndSettle();
    expect(find.byType(CourseDetailPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(source, findsOneWidget);
  });

  testWidgets('narrow weekly flight hides detail copy until it fits', (
    tester,
  ) async {
    await tester.pumpWidget(const TimetableP0App());
    await tester.tap(find.byKey(const ValueKey('nav-week')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CourseHeroCard).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    final flight = find.byKey(const ValueKey('course-flight-surface'));
    expect(flight, findsOneWidget);
    expect(
      find.descendant(of: flight, matching: find.text('课程详情')),
      findsNothing,
    );
    expect(
      find.descendant(of: flight, matching: find.text('下一节课程  /  NEXT CLASS')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('back during flight clears overlay and allows reopening', (
    tester,
  ) async {
    await tester.pumpWidget(const TimetableP0App());
    final source = find.byKey(const ValueKey('featured-course'));

    await tester.tap(source);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('course-flight-surface')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(CourseDetailPage), findsNothing);
    expect(find.byKey(const ValueKey('course-flight-surface')), findsNothing);

    await tester.tap(source);
    await tester.pumpAndSettle();
    expect(find.byType(CourseDetailPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rapid repeated taps open only one detail route', (tester) async {
    await tester.pumpWidget(const TimetableP0App());
    final source = find.byKey(const ValueKey('featured-course'));

    await tester.tap(source);
    await tester.tap(source, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(CourseDetailPage), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(CourseDetailPage), findsNothing);
    expect(find.byKey(const ValueKey('course-flight-surface')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large text and the last period remain above floating nav', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const TimetableP0App());
    await tester.tap(find.byKey(const ValueKey('nav-week')));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -1200),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      tester.getBottomLeft(find.text('11–12')).dy,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('nav-week'))).dy),
    );
  });

  testWidgets('reduced motion opens detail without a hero flight', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(const TimetableP0App());
    await tester.tap(find.byKey(const ValueKey('featured-course')));
    await tester.pumpAndSettle();
    expect(find.byType(CourseDetailPage), findsOneWidget);
    expect(find.byKey(const ValueKey('course-flight-surface')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long course title does not overlap detail time at large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const TimetableP0App());
    await tester.tap(find.byKey(const ValueKey('nav-week')));
    await tester.pumpAndSettle();
    final source = find.byKey(const ValueKey('grid-demo-wednesday-research'));
    await tester.ensureVisible(source);
    await tester.tap(source);
    await tester.pumpAndSettle();

    final detail = find.byType(CourseDetailPage);
    final title = find.descendant(
      of: detail,
      matching: find.text('社会发展与公共议题研讨'),
    );
    final time = find.descendant(
      of: detail,
      matching: find.text('11:55–12:35  ·  示例教室 B'),
    );
    expect(
      tester.getBottomLeft(title).dy,
      lessThan(tester.getTopLeft(time).dy),
    );
    expect(tester.takeException(), isNull);
  });
}
