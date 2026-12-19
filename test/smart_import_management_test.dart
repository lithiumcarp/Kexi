import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/importing/import_document.dart';
import 'package:ruqiclass_p0/importing/import_plan.dart';
import 'package:ruqiclass_p0/p2_forms.dart';
import 'package:ruqiclass_p0/p2_my.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'reminder_store_test.dart' show RecordingReminders;
import 'multiple_timetables_test.dart' show multiSample;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  Future<P2Store> storeFor(WidgetTester tester) async {
    late P2Store store;
    await tester.runAsync(() async {
      final repo = await SqliteScheduleRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      store = P2Store(
        openRepository: () async => repo,
        reminders: RecordingReminders(),
      );
      await store.load();
    });
    addTearDown(store.dispose);
    tester.view.physicalSize = const Size(700, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    return store;
  }

  Future<void> showManagement(
    WidgetTester tester,
    P2Store store,
    List<Widget> opened,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: P2CourseManagementPage(
          store: store,
          openPage: (page) async {
            opened.add(page);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'my overview includes imported dated arrangements in the arrangement count',
    (tester) async {
      final store = await storeFor(tester);
      store.snapshot = multiSample();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P2MyContent(store: store, openPage: (_) async {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final stat = find
          .ancestor(of: find.text('上课安排'), matching: find.byType(Column))
          .first;
      expect(
        find.descendant(of: stat, matching: find.text('2')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'clock imported dates appear with exact times and independent locations and route to edit',
    (tester) async {
      final store = await storeFor(tester);
      final document = parseSmartImport(
        const SmartImportRequest(
          name: 'clock.csv',
          text: 'Course Name,Day,Start Time,End Time,Weeks,Teacher,Room\nMath,Wednesday,11:55,12:35,1,Teacher B,B202\nMath,Monday,08:30,10:00,1,Teacher A,A101\n',
        ),
      );
      var next = 0;
      final plan = SmartImportPlanner.plan(
        current: store.snapshot!,
        rows: document.rows,
        term: TeachingTerm(
          id: 'term',
          firstMonday: CalendarDate(2026, 9, 28),
          totalWeeks: 20,
        ),
        periods: const [],
        newId: (prefix) => '$prefix-${next++}',
      );
      expect(plan.canCommit, true);
      expect(plan.draft.rules, isEmpty);
      await tester.runAsync(
        () => store.commitImport(
          id: 'clock',
          targetId: store.activeTimetableId,
          expectedRevision: store.snapshot!.revision,
          draft: plan.draft,
          filename: 'clock.csv',
        ),
      );
      final course = store.snapshot!.courses.single;
      final opened = <Widget>[];
      await showManagement(tester, store, opened);
      expect(find.text('上课安排 · 2 条'), findsOneWidget);
      expect(find.text('暂无常规上课安排'), findsNothing);
      expect(find.text('指定日期安排'), findsNothing);
      await tester.tap(find.byKey(Key('manage-arrangements-${course.id}')));
      await tester.pumpAndSettle();
      expect(find.text('指定日期安排'), findsOneWidget);
      expect(find.text('2026-09-28 · 08:30–10:00'), findsOneWidget);
      expect(find.text('2026-09-30 · 11:55–12:35'), findsOneWidget);
      expect(find.text('Teacher A · A101'), findsOneWidget);
      expect(find.text('Teacher B · B202'), findsWidgets);
      final sorted = [...store.snapshot!.additions]
        ..sort((a, b) => a.actualDate.compareTo(b.actualDate));
      final first = find.byKey(Key('manage-addition-${sorted.first.id}'));
      final last = find.byKey(Key('manage-addition-${sorted.last.id}'));
      expect(tester.getTopLeft(first).dy, lessThan(tester.getTopLeft(last).dy));
      await tester.tap(first);
      expect(opened.single, isA<P2MakeupPage>());
      expect((opened.single as P2MakeupPage).editingId, sorted.first.id);
      expect((opened.single as P2MakeupPage).store, same(store));
    },
  );

  testWidgets(
    'dated arrangements build thirty at a time and remain collapsible',
    (tester) async {
      final store = await storeFor(tester);
      store.snapshot = ScheduleSnapshot(
        courses: [Course(id: 'c', fullName: '大量指定日期课程', room: 'A101')],
        additions: [
          for (var i = 4999; i >= 0; i--)
            AddedOccurrence(
              id: 'dated-$i',
              courseId: 'c',
              actualDate: CalendarDate(2026, 9, 28).addDays(i),
              startMinute: 480,
              endMinute: 520,
            ),
        ],
      );
      await showManagement(tester, store, []);
      expect(find.text('上课安排 · 5000 条'), findsOneWidget);
      expect(find.byKey(const Key('manage-addition-dated-0')), findsNothing);
      await tester.tap(find.byKey(const Key('manage-arrangements-c')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('manage-addition-dated-0')), findsOneWidget);
      expect(find.byKey(const Key('manage-addition-dated-29')), findsOneWidget);
      expect(find.byKey(const Key('manage-addition-dated-30')), findsNothing);
      final more = find.byKey(const Key('manage-additions-more-c'));
      await tester.scrollUntilVisible(
        more.hitTestable(),
        600,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('manage-addition-dated-59')), findsOneWidget);
      expect(find.byKey(const Key('manage-addition-dated-60')), findsNothing);
      final header = find.byKey(const Key('manage-arrangements-c'));
      await tester.scrollUntilVisible(
        header.hitTestable(),
        -600,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('manage-addition-dated-0')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'mixed weekly and dated courses count both and retain weekly edit route',
    (tester) async {
      final store = await storeFor(tester);
      store.snapshot = multiSample();
      final opened = <Widget>[];
      await showManagement(tester, store, opened);
      expect(find.text('上课安排 · 2 条'), findsOneWidget);
      await tester.tap(find.byKey(const Key('manage-arrangements-c')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('manage-rule-r')), findsOneWidget);
      expect(find.byKey(const Key('manage-addition-a')), findsOneWidget);
      await tester.tap(find.byKey(const Key('manage-rule-r')));
      expect(opened.single, isA<P2MeetingPage>());
      expect((opened.single as P2MeetingPage).editingRuleId, 'r');
    },
  );
}
