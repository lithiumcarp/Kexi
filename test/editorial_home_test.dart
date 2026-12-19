import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_app.dart';
import 'package:ruqiclass_p0/p2_grid.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);
  for (final reduced in [false, true]) {
    testWidgets(
      'editorial timeline and native Hero survive return, reduced=$reduced',
      (tester) async {
        tester.view.physicalSize = const Size(320, 844);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(disableAnimations: reduced);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final folder = Directory.systemTemp.createTempSync('editorial_');
        Future<SqliteScheduleRepository> open() =>
            SqliteScheduleRepository.open(
              path: '${folder.path}/schedule.db',
              factory: databaseFactoryFfi,
            );
        await tester.runAsync(() async {
          final repo = await open();
          await repo.save(
            ScheduleSnapshot(
              term: TeachingTerm(
                id: 't',
                firstMonday: CalendarDate(2026, 10, 5),
                totalWeeks: 20,
              ),
              periods: [
                PeriodSlot(
                  id: 'p',
                  label: '第 1 节',
                  startMinute: 480,
                  endMinute: 525,
                  order: 0,
                ),
              ],
              courses: [
                Course(
                  id: 'c',
                  fullName: '合成验证·很长的课程名称',
                  teacher: '测试教师',
                  room: '测试教室',
                ),
              ],
              rules: [
                MeetingRule(
                  id: 'r',
                  courseId: 'c',
                  weekday: 2,
                  slotId: 'p',
                  weeks: WeekPattern.range(1, 20),
                ),
              ],
            ),
          );
          await repo.close();
        });
        await tester.pumpWidget(
          TimetableP2App(
            openRepository: open,
            now: () => DateTime(2026, 10, 6, 8, 10),
          ),
        );
        for (
          var i = 0;
          i < 50 && find.byKey(const Key('p2-home-date')).evaluate().isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(find.byType(P2WeekGrid), findsNothing);
        expect(find.byKey(const Key('p2-brand-header')), findsNothing);
        final featured = find.byKey(const Key('p2-card-featured-r@2026-10-06'));
        final title = find.descendant(
          of: featured,
          matching: find.text('合成验证·很长的课程名称'),
        );
        final time = find.descendant(
          of: featured,
          matching: find.text('08:00 – 08:45'),
        );
        final metadata = find.descendant(
          of: featured,
          matching: find.text('测试教室'),
        );
        expect(
          tester.getRect(time).bottom + 7,
          lessThanOrEqualTo(tester.getRect(title).top),
        );
        expect(
          tester.getRect(title).bottom + 7,
          lessThanOrEqualTo(tester.getRect(metadata).top),
        );
        final quote = find.byKey(const Key('quote-body'));
        expect(
          tester.getRect(featured).bottom,
          lessThan(tester.getRect(quote).top),
        );
        expect(tester.widget<Text>(quote).style!.fontFamily, 'ShiguangSerif');
        expect(tester.widget<Text>(quote).style!.fontSize, 22);
        await tester.ensureVisible(find.byKey(const Key('quote-full-open')));
        await tester.tap(find.byKey(const Key('quote-full-open')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('quote-full-body')), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.byKey(const Key('p2-home-date'))).bottom,
          lessThan(tester.getRect(quote).top),
        );
        final timeline = find.byKey(const Key('p2-card-today-r@2026-10-06'));
        await Scrollable.ensureVisible(tester.element(timeline), alignment: .5);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(timeline).bottom,
          lessThan(tester.getRect(find.byKey(const Key('p2-nav-0'))).top),
        );
        await tester.tap(timeline);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        if (!reduced) {
          expect(find.byKey(const Key('p2-course-flight')), findsOneWidget);
        }
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('p2-course-flight')), findsNothing);
        await tester.tap(timeline);
        await tester.pumpAndSettle();
        expect(find.text('修改范围'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          folder.deleteSync(recursive: true);
        });
      },
    );
  }
}
