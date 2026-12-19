import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_app.dart';
import 'package:ruqiclass_p0/p2_course_card.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'p2_flow_test.dart' show waitForUi;

const _navigation = MethodChannel('app.ruqiclass.carp/widget-navigation');

/// Deliver a native-to-Dart channel call to the actual app handler.
Future<void> _invokePlatformMethodCall(
  WidgetTester tester,
  Map<String, Object> arguments,
) {
  final replied = Completer<void>();
  tester.binding.channelBuffers.push(
    _navigation.name,
    const StandardMethodCodec().encodeMethodCall(MethodCall('open', arguments)),
    (reply) {
      try {
        if (reply != null) const StandardMethodCodec().decodeEnvelope(reply);
        replied.complete();
      } catch (error, stack) {
        replied.completeError(error, stack);
      }
    },
  );
  return replied.future;
}

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets(
    'second desktop tap replaces an open detail, deleted binding reports an error',
    (tester) async {
      final folder = Directory.systemTemp.createTempSync(
        'widget_navigation_263_',
      );
      Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
        path: '${folder.path}/schedule.db',
        factory: databaseFactoryFfi,
      );
      await tester.runAsync(() async {
        final repository = await open();
        await repository.save(
          ScheduleSnapshot(
            term: TeachingTerm(
              id: 'synthetic-term',
              firstMonday: CalendarDate(2026, 10, 19),
              totalWeeks: 2,
            ),
            periods: [
              PeriodSlot(
                id: 'first-slot',
                label: '第一节',
                startMinute: 480,
                endMinute: 530,
                order: 0,
              ),
              PeriodSlot(
                id: 'second-slot',
                label: '第二节',
                startMinute: 540,
                endMinute: 590,
                order: 1,
              ),
            ],
            courses: [
              Course(id: 'math', fullName: '合成高等数学', room: '示例教学楼 301'),
              Course(id: 'english', fullName: '合成大学英语', room: '示例综合楼 202'),
            ],
            rules: [
              MeetingRule(
                id: 'math-rule',
                courseId: 'math',
                weekday: 1,
                slotId: 'first-slot',
                weeks: WeekPattern.range(1, 2),
              ),
              MeetingRule(
                id: 'english-rule',
                courseId: 'english',
                weekday: 1,
                slotId: 'second-slot',
                weeks: WeekPattern.range(1, 2),
              ),
            ],
          ),
        );
        await repository.savePreferences(
          const LocalPreferences(
            optionalSetupStage: OptionalSetupStage.done,
            reduceMotion: true,
            quotesEnabled: false,
            hapticFeedback: false,
            remindersEnabled: false,
          ),
        );
        await repository.close();
      });

      final messenger = tester.binding.defaultBinaryMessenger;
      const mockedChannels = [
        _navigation,
        MethodChannel('app.ruqiclass.carp/home-widgets'),
        MethodChannel('app.ruqiclass.carp/reminders'),
      ];
      messenger.setMockMethodCallHandler(_navigation, (_) async => null);
      messenger.setMockMethodCallHandler(
        mockedChannels[1],
        (call) async => call.method == 'status'
            ? {'pinSupported': false, 'count': 0}
            : null,
      );
      messenger.setMockMethodCallHandler(
        mockedChannels[2],
        (_) async => {'supported': false},
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          if (folder.existsSync()) folder.deleteSync(recursive: true);
        });
        for (final channel in mockedChannels) {
          messenger.setMockMethodCallHandler(channel, null);
        }
      });

      await tester.pumpWidget(
        TimetableP2App(
          openRepository: open,
          now: () => DateTime(2026, 10, 19, 7, 30),
        ),
      );
      await waitForUi(tester, find.byKey(const Key('p2-home-date')));
      Finder detail(String courseId) => find.byWidgetPredicate(
        (widget) =>
            widget is P2DetailPage && widget.occurrence.courseId == courseId,
      );
      Map<String, Object> launch(String courseId) => {
        'timetableId': 'default',
        'courseId': courseId,
        'originId': '$courseId-rule@2026-10-19',
        'date': '2026-10-19',
      };

      await _invokePlatformMethodCall(tester, launch('math'));
      await waitForUi(tester, detail('math'));
      expect(detail('math'), findsOneWidget);

      // Keep the first route open: no back navigation may release a launch lock.
      await _invokePlatformMethodCall(tester, launch('english'));
      await waitForUi(tester, detail('english'));
      expect(detail('english'), findsOneWidget);
      expect(detail('math'), findsNothing);
      expect(find.byType(P2DetailPage), findsOneWidget);

      await _invokePlatformMethodCall(tester, {
        ...launch('math'),
        'timetableId': 'deleted-timetable',
      });
      await waitForUi(tester, find.text('这份课表已删除，请重新配置桌面组件。'));
      expect(detail('english'), findsOneWidget);
      expect(find.byType(P2DetailPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
