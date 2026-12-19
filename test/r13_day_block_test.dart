// R13 gate: single-day block keeps the room at 12sp, puts the time in the
// bottom row, keeps the title clear of the subject badge, and marks an
// overlap with an edge tint rather than a glyph on the badge.
// Synthetic data; Flutter test renderer, not a device.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_app.dart';
import 'package:ruqiclass_p0/r11/day_timeline.dart';

import 'p2_flow_test.dart' show waitForUi;

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets('short courses keep a gap before nearby or adjacent courses', (
    tester,
  ) async {
    final date = CalendarDate(2026, 11, 11);
    ResolvedOccurrence item(String id, int start, int end) =>
        ResolvedOccurrence(
          originId: id,
          courseId: id,
          title: id,
          actualDate: date,
          startMinute: start,
          endMinute: end,
        );

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: SingleChildScrollView(
              child: R11DayTimeline(
                date: date,
                items: [
                  item('reading', 470, 500),
                  item('politics', 510, 600),
                  item('lab', 600, 645),
                ],
                cardBuilder: (occurrence, _) => Text(
                  occurrence.title,
                  key: ValueKey('card-${occurrence.originId}'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    Rect card(String id) => tester.getRect(find.byKey(ValueKey('card-$id')));
    expect(card('reading').height, greaterThanOrEqualTo(57.99));
    expect(card('politics').top - card('reading').bottom, greaterThan(8));
    expect(card('lab').top - card('politics').bottom, closeTo(8, .01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('R13: day block layout and overlap edge', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final dir = Directory.systemTemp.createTempSync('r13day_');
    Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
      path: '${dir.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
    await t.runAsync(() async {
      final r = await open();
      await r.save(
        ScheduleSnapshot(
          term: TeachingTerm(
            id: 't',
            firstMonday: CalendarDate(2026, 9, 7),
            totalWeeks: 18,
          ),
          courses: [
            Course(
              id: 'calc',
              fullName: '高等数学',
              shortName: '高数',
              colorValue: 0xFF6275AF,
              iconKey: 'calculator',
              room: '第一教学楼 A302 多媒体',
            ),
            Course(id: 'eng', fullName: '大学英语', colorValue: 0xFFB0624A),
          ],
          rules: [
            MeetingRule(
              id: 'calc-mon',
              courseId: 'calc',
              weekday: 1,
              startMinute: 480,
              endMinute: 525,
              weeks: WeekPattern.range(1, 18),
            ),
            MeetingRule(
              id: 'eng-mon',
              courseId: 'eng',
              weekday: 1,
              startMinute: 600,
              endMinute: 690,
              weeks: WeekPattern.range(1, 18),
            ),
            MeetingRule(
              id: 'calc-mon2',
              courseId: 'calc',
              weekday: 1,
              startMinute: 630,
              endMinute: 720,
              weeks: WeekPattern.range(1, 18),
            ),
            MeetingRule(
              id: 'calc-pm',
              courseId: 'calc',
              weekday: 1,
              startMinute: 840,
              endMinute: 885,
              weeks: WeekPattern.range(1, 18),
            ),
          ],
          changes: [
            OccurrenceChange.cancel(
              ruleId: 'calc-pm',
              originalDate: CalendarDate(2026, 9, 14),
              revision: 1,
            ),
          ],
        ),
      );
      await r.savePreferences(
        const LocalPreferences(quotesEnabled: false, reminderPrompted: true),
      );
      await r.close();
    });
    addTearDown(() async {
      await t.pumpWidget(const SizedBox());
      await t.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await dir.delete(recursive: true);
      });
    });
    await t.pumpWidget(
      TimetableP2App(openRepository: open, now: () => DateTime(2026, 9, 14, 7)),
    );
    await waitForUi(t, find.byKey(const Key('p2-home-date')));
    await t.tap(find.byKey(const Key('p2-nav-1')));
    await t.pumpAndSettle();
    final tl = find.byKey(const Key('r11-day-timeline'));
    expect(tl, findsOneWidget);

    // Time rides in the block's bottom row; room is 12sp ink.
    final time = find.descendant(of: tl, matching: find.text('08:00–08:45'));
    expect(time, findsOneWidget);
    final room = find.descendant(of: tl, matching: find.text('第一教学楼 A302 多媒体'));
    expect(room, findsWidgets);
    expect(t.widget<Text>(room.first).style!.fontSize, 12);
    expect(
      (t.getCenter(room.first).dy - t.getCenter(time).dy).abs(),
      lessThan(14),
    );

    // Overlap: edge tint on both blocks, no warning glyph.
    expect(
      find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key as ValueKey<String>).value.startsWith('day-clash-'),
      ),
      findsNWidgets(2),
    );
    expect(
      find.descendant(
        of: tl,
        matching: find.byIcon(Icons.warning_amber_rounded),
      ),
      findsNothing,
    );

    // Cancelled class: dashed placeholder at its time; tap restores it.
    final off = find.byKey(const ValueKey('day-off-calc-pm@2026-09-14'));
    await t.ensureVisible(off);
    await t.pumpAndSettle();
    expect(
      find.descendant(of: off, matching: find.text('已停课 · 点按恢复')),
      findsOneWidget,
    );
    await t.tap(off);
    await waitForUi(t, find.byKey(const ValueKey('day-calc-pm@2026-09-14')));
    expect(off, findsNothing);
  });
}
