// Explicit opt-in fixture generator for the owned emulator. Never uses user data.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/reminder_plan.dart';
import 'package:ruqiclass_p0/local_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('generate current-schema synthetic reminder fixture', () async {
    final target = Platform.environment['REMINDER_FIXTURE_OUT'];
    if (target == null) throw StateError('Set REMINDER_FIXTURE_OUT explicitly');
    final out = Directory(target);
    await out.create(recursive: true);
    sqfliteFfiInit();
    final repo = await SqliteScheduleRepository.open(
      path: '${out.path}/ruqiclass.db',
      factory: databaseFactoryFfi,
    );
    final now = DateTime.now();
    final start = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
    ).add(const Duration(minutes: 17));
    final later = start.add(const Duration(days: 4));
    final monday = now.subtract(Duration(days: now.weekday - 1));
    try {
      final previous = await repo.loadState();
      await repo.save(
        ScheduleSnapshot(
          revision: previous.snapshot.revision,
          term: TeachingTerm(
            id: 'test-term',
            firstMonday: CalendarDate(monday.year, monday.month, monday.day),
            totalWeeks: 16,
          ),
          periods: [
            PeriodSlot(
              id: 'test-slot',
              label: '1',
              startMinute: 540,
              endMinute: 580,
              order: 0,
            ),
          ],
          courses: [
            Course(id: 'test-course', fullName: '后台可靠性验证课', room: '合成测试教室'),
          ],
          additions: [
            for (final (id, at) in [
              ('alarm-one', start),
              ('future-anchor', later),
            ])
              AddedOccurrence(
                id: id,
                courseId: 'test-course',
                actualDate: CalendarDate(at.year, at.month, at.day),
                startMinute: at.hour * 60 + at.minute,
                endMinute: at.hour * 60 + at.minute + 6,
              ),
          ],
        ),
      );
      const prefs = LocalPreferences(
        remindersEnabled: true,
        liveActivities: false,
        reminderPrompted: true,
        quotesEnabled: false,
        frostedGlass: false,
        liquidGlass: false,
      );
      await repo.savePreferences(prefs);
      final state = await repo.loadState();
      final plan = ReminderPlan.fromSchedule(
        state.snapshot,
        prefs,
        timetableId: state.activeId,
      ).toJson();
      await File('${out.path}/course_reminders_v1.json')
          .writeAsString(jsonEncode(plan));
      await File('${out.path}/expected.json').writeAsString(
        jsonEncode({
          'schema': SqliteScheduleRepository.schemaVersion,
          'revision': state.snapshot.revision,
          'fireEpoch': start
              .subtract(const Duration(minutes: 15))
              .millisecondsSinceEpoch,
          'fireLocal': plan['events'],
        }),
      );
    } finally {
      await repo.close();
    }
  });
}
