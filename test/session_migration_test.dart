import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';

void main() {
  setUpAll(sqfliteFfiInit);
  test(
    'explicit groups persist through saving reopening and stable course links',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'ruqiclass-session-persist-',
      );
      final file = '${directory.path}/ruqiclass.db';
      final repo = await SqliteScheduleRepository.open(
        path: file,
        factory: databaseFactoryFfi,
      );
      final periods = [
        PeriodSlot(
          id: 'reading',
          label: '早读',
          startMinute: 420,
          endMinute: 450,
          order: 0,
          session: SchoolSession.earlyReading,
        ),
        PeriodSlot(
          id: 'am',
          label: '第 1 节',
          startMinute: 765,
          endMinute: 805,
          order: 1,
          session: SchoolSession.morning,
        ),
        PeriodSlot(
          id: 'pm',
          label: '第 2 节',
          startMinute: 840,
          endMinute: 885,
          order: 2,
          session: SchoolSession.afternoon,
        ),
        PeriodSlot(
          id: 'evening',
          label: '晚自习',
          startMinute: 1140,
          endMinute: 1200,
          order: 3,
          session: SchoolSession.eveningStudy,
        ),
      ];
      await repo.save(
        ScheduleSnapshot(
          term: TeachingTerm(
            id: 't',
            firstMonday: CalendarDate(2026, 10, 5),
            totalWeeks: 20,
          ),
          periods: periods,
          courses: [Course(id: 'c', fullName: '演示')],
          rules: [
            MeetingRule(
              id: 'r',
              courseId: 'c',
              weekday: 1,
              slotId: 'reading',
              weeks: WeekPattern.range(1, 20),
            ),
          ],
        ),
      );
      await repo.close();
      final reopened = await SqliteScheduleRepository.open(
        path: file,
        factory: databaseFactoryFfi,
      );
      try {
        final snapshot = await reopened.load();
        expect(snapshot.periods.map((p) => p.session), SchoolSession.values);
        expect(snapshot.periods.map((p) => p.id), periods.map((p) => p.id));
        expect(
          snapshot.periods.map((p) => p.startMinute),
          periods.map((p) => p.startMinute),
        );
        expect(snapshot.rules.single.slotId, 'reading');
      } finally {
        await reopened.close();
        await directory.delete(recursive: true);
      }
    },
  );
  test(
    'v1 upgrade adds nullable session without changing existing period rows',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'ruqiclass-session-upgrade-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = '${directory.path}/ruqiclass.db';
      final first = await SqliteScheduleRepository.open(
        path: file,
        factory: databaseFactoryFfi,
      );
      await first.close();
      final legacy = await databaseFactoryFfi.openDatabase(file);
      for (final table in [
        'import_batches',
        'import_drafts',
        'import_recipes',
        'ai_schedule_actions',
      ]) {
        await legacy.execute('DROP TABLE $table');
      }
      await legacy.execute('DROP TABLE active_timetable');
      await legacy.execute('DROP TABLE timetables');
      final columns = await legacy.rawQuery('PRAGMA table_info(period_slots)');
      if (columns.any((c) => c['name'] == 'session')) {
        await legacy.execute('ALTER TABLE period_slots DROP COLUMN session');
      }
      await legacy.execute('PRAGMA user_version=1');
      await legacy.insert('terms', {
        'singleton': 1,
        'id': 't',
        'first_monday': '2026-10-05',
        'total_weeks': 20,
      });
      await legacy.insert('period_slots', {
        'id': 'legacy-morning',
        'label': '第 6 节',
        'start_minute': 715,
        'end_minute': 755,
        'display_order': 0,
      });
      await legacy.insert('courses', {'id': 'c', 'full_name': '迁移演示'});
      await legacy.insert('meeting_rules', {
        'id': 'r',
        'course_id': 'c',
        'weekday': 1,
        'slot_id': 'legacy-morning',
        'week_kind': 'range',
        'week_start': 1,
        'week_end': 20,
        'custom_weeks_json': '[]',
      });
      final rows = await legacy.query('period_slots');
      final rules = await legacy.query('meeting_rules');
      await legacy.close();
      final upgraded = await SqliteScheduleRepository.open(
        path: file,
        factory: databaseFactoryFfi,
      );
      final loaded = await upgraded.load();
      expect(loaded.periods.single.startMinute, 715);
      expect(loaded.periods.single.endMinute, 755);
      expect(loaded.rules.single.slotId, 'legacy-morning');
      await upgraded.close();
      final verify = await databaseFactoryFfi.openDatabase(file);
      try {
        final migrated = await verify.query('period_slots');
        expect(migrated.single.containsKey('session'), isTrue);
        expect(migrated.single['session'], isNull);
        expect(
          migrated
              .map((row) => Map<String, Object?>.from(row)..remove('session'))
              .toList(),
          rows,
        );
        expect(await verify.query('meeting_rules'), rules);
        expect(
          (await verify.rawQuery('PRAGMA integrity_check'))
              .single
              .values
              .single,
          'ok',
        );
      } finally {
        await verify.close();
      }
    },
  );
}
