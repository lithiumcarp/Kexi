import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_app.dart';
import 'package:ruqiclass_p0/p2_course_card.dart';
import 'package:ruqiclass_p0/p2_inputs.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'p2_flow_test.dart' show waitForUi;

void main() {
  setUpAll(sqfliteFfiInit);

  Future<CalendarDate> start(
    WidgetTester tester, {
    bool longDetail = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dir = Directory.systemTemp.createTempSync('motion_ui_');
    final db = '${dir.path}/schedule.db';
    Future<SqliteScheduleRepository> open() =>
        SqliteScheduleRepository.open(path: db, factory: databaseFactoryFfi);
    final now = DateTime.now();
    final date = CalendarDate(now.year, now.month, now.day);
    final monday = date.addDays(1 - now.weekday);
    await tester.runAsync(() async {
      final repo = await open();
      await repo.save(
        ScheduleSnapshot(
          term: TeachingTerm(id: 't', firstMonday: monday, totalWeeks: 12),
          periods: [
            PeriodSlot(
              id: 'a',
              label: '第 1 节',
              startMinute: 480,
              endMinute: 525,
              order: 0,
            ),
          ],
          courses: [
            Course(id: 'c', fullName: longDetail ? '动效合成长课程名称' * 18 : '动效合成课程'),
          ],
          rules: [
            MeetingRule(
              id: 'r',
              courseId: 'c',
              weekday: 1,
              slotId: 'a',
              weeks: WeekPattern.range(1, 12),
            ),
          ],
        ),
      );
      await repo.close();
    });
    await tester.pumpWidget(TimetableP2App(openRepository: open));
    await waitForUi(tester, find.byKey(const Key('home-shiguang')));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await databaseFactoryFfi.deleteDatabase(db);
        await dir.delete(recursive: true);
      });
    });
    return monday;
  }

  testWidgets(
    'one navigation capsule moves; rapid tabs keep one page and fixed bottom',
    (tester) async {
      await start(tester);
      final indicator = find.byKey(const Key('p2-nav-indicator'));
      expect(indicator, findsOneWidget);
      final nav = find.byKey(const Key('p2-nav-0'));
      final bottom = tester.getRect(nav).bottom;
      final initial = tester.getCenter(indicator).dx;
      await tester.tap(find.byKey(const Key('p2-nav-1')));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const Key('home-shiguang')), findsOneWidget);
      expect(find.byKey(const Key('p2-week-heading')), findsNothing);
      await tester.tap(find.byKey(const Key('p2-nav-2')));
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tap(find.byKey(const Key('p2-nav-1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('p2-week-heading')), findsOneWidget);
      expect(find.byKey(const Key('home-shiguang')), findsNothing);
      expect(find.text('我的课表'), findsNothing);
      expect(tester.getCenter(indicator).dx, greaterThan(initial));
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('p2-nav-2')));
      await tester.pumpAndSettle();
      expect(tester.getRect(nav).bottom, closeTo(bottom, 0.1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'rapid week changes transition a single grid to latest requested week',
    (tester) async {
      await start(tester);
      await tester.tap(find.byKey(const Key('p2-nav-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('p2-next-week')));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const Key('p2-week-grid-1')), findsNothing);
      expect(find.byKey(const Key('p2-week-grid-2')), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const Key('p2-next-week')));
        await tester.pump(const Duration(milliseconds: 15));
      }
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('p2-week-grid-5')), findsOneWidget);
      expect(find.textContaining('第 5 / 12 教学周'), findsOneWidget);
      expect(find.byKey(const Key('p2-week-grid-1')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'detail uses live backdrop blur and interrupted return removes it',
    (tester) async {
      final monday = await start(tester);
      await tester.tap(find.byKey(const Key('p2-nav-1')));
      await tester.pumpAndSettle();
      final card = find.byKey(Key('p2-card-grid-r@${monday.iso}'));
      await tester.tap(card);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      final blur = find.byKey(const Key('p2-detail-blur'));
      expect(blur, findsOneWidget);
      expect(tester.widget<BackdropFilter>(blur).enabled, isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(blur, findsNothing);
      expect(find.text('修改范围'), findsNothing);
      expect(card, findsOneWidget);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(blur, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'scrolled detail keeps its offset after Hero detaches on return',
    (tester) async {
      final monday = await start(tester, longDetail: true);
      tester.view.physicalSize = const Size(390, 520);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('p2-nav-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('p2-card-grid-r@${monday.iso}')));
      await tester.pumpAndSettle();
      final scroll = find.byKey(const Key('p2-detail-scroll'));
      await tester.drag(scroll, const Offset(0, -180));
      await tester.pumpAndSettle();
      final controller = tester
          .widget<SingleChildScrollView>(scroll)
          .controller!;
      final offset = controller.offset;
      expect(offset, greaterThan(20));
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      final flight = tester.widget<P2CourseSurface>(
        find.byKey(const Key('p2-course-flight')),
      );
      expect(flight.flightScrollOffset, greaterThan(offset * .8));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('p2-course-flight')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'date panel keeps content while closing and joins its button container',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P2DateField(
              label: '测试日期',
              value: CalendarDate(2026, 10, 1),
              onChanged: (_) {},
            ),
          ),
        ),
      );
      final surface = find.byKey(const Key('p2-field-测试日期'));
      expect(surface, findsOneWidget);
      final collapsed = tester.getSize(surface).height;
      await tester.tap(find.byKey(const Key('测试日期-button')));
      await tester.pumpAndSettle();
      expect(tester.getSize(surface).height, greaterThan(collapsed));
      await tester.tap(find.byKey(const Key('测试日期-button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const Key('date-2026-10-01')), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('date-2026-10-01')), findsNothing);
      expect(tester.getSize(surface).height, closeTo(collapsed, 0.1));
      expect(tester.takeException(), isNull);
    },
  );
}
