// R11 C01 gate: university free-time meetings, week patterns, conflicts,
// single-occurrence identity, v5 -> v6 migration and backup compatibility.
// Synthetic data only.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_schedule_actions.dart';
import 'package:ruqiclass_p0/data/schema_v6_migration.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/csv_backup.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';
import 'package:ruqiclass_p0/domain/reminder_plan.dart';
import 'package:ruqiclass_p0/domain/schedule_editing.dart';
import 'package:ruqiclass_p0/local_preferences.dart';

final term = TeachingTerm(
  id: 'u-term',
  firstMonday: CalendarDate(2026, 9, 7),
  totalWeeks: 18,
);

ScheduleSnapshot universitySample({int revision = 0}) => ScheduleSnapshot(
  term: term,
  courses: [
    Course(id: 'calc', fullName: '高等数学', colorValue: 0xFF6275AF, iconKey: 'calculator'),
    Course(id: 'eng', fullName: '大学英语', colorValue: 0xFF4D8AAB),
  ],
  rules: [
    // A: one course, three meetings with independent time, weeks, place.
    MeetingRule(id: 'calc-mon', courseId: 'calc', weekday: 1, startMinute: 540, endMinute: 630, weeks: WeekPattern.range(1, 18), roomOverride: '综合楼 301'),
    MeetingRule(id: 'calc-wed', courseId: 'calc', weekday: 3, startMinute: 810, endMinute: 905, weeks: WeekPattern.range(1, 8), roomOverride: '综合楼 105'),
    MeetingRule(id: 'calc-fri', courseId: 'calc', weekday: 5, startMinute: 900, endMinute: 1040, weeks: WeekPattern.custom({3, 5, 7}), roomOverride: '实验楼 B2'),
    // B: overlapping time but mutually exclusive weeks.
    MeetingRule(id: 'eng-mon-even', courseId: 'eng', weekday: 1, startMinute: 560, endMinute: 650, weeks: WeekPattern.even(2, 18)),
  ],
  revision: revision,
);

void main() {
  setUpAll(sqfliteFfiInit);

  test('A: three meetings of one course resolve independently; editing Friday keeps Monday/Wednesday', () {
    final s = universitySample();
    final r = OccurrenceResolver(s);
    final week3 = r.forTeachingWeek(3).where((o) => o.courseId == 'calc').toList();
    expect(week3.map((o) => (o.actualDate.weekday, o.startMinute, o.endMinute, o.room)), [
      (1, 540, 630, '综合楼 301'),
      (3, 810, 905, '综合楼 105'),
      (5, 900, 1040, '实验楼 B2'),
    ]);
    expect(r.forTeachingWeek(9).where((o) => o.courseId == 'calc').map((o) => o.actualDate.weekday), [1]);
    expect(r.forTeachingWeek(4).any((o) => o.ruleId == 'calc-fri'), isFalse);
    final fri = s.rules.singleWhere((x) => x.id == 'calc-fri');
    final edited = ScheduleEditing.updateMeeting(s, fri.copyWith(startMinute: 840, endMinute: 960), allowConflicts: true);
    final after = OccurrenceResolver(edited);
    final mondayBefore = r.forTeachingWeek(1).where((o) => o.ruleId == 'calc-mon').single;
    final mondayAfter = after.forTeachingWeek(1).where((o) => o.ruleId == 'calc-mon').single;
    expect((mondayAfter.originId, mondayAfter.startMinute, mondayAfter.endMinute), (mondayBefore.originId, mondayBefore.startMinute, mondayBefore.endMinute));
    expect(after.forTeachingWeek(5).singleWhere((o) => o.ruleId == 'calc-fri').startMinute, 840);
    expect(after.forTeachingWeek(5).singleWhere((o) => o.ruleId == 'calc-wed').startMinute, 810);
  });

  test('B: exclusive weeks never conflict; real same-date overlap is reported and kept', () {
    final s = universitySample();
    final odd = OccurrenceResolver(s).forTeachingWeek(1);
    expect(odd.where((o) => o.actualDate.weekday == 1).length, 1);
    final conflicts = OccurrenceResolver(s).findConflicts();
    // Week 2,4,6...: calc-mon 09:00-10:30 vs eng 09:20-10:50 truly overlap.
    expect(conflicts, isNotEmpty);
    expect(conflicts.every((c) => c.actualDate.weekday == 1 && term.weekOf(c.actualDate)!.isEven), isTrue);
    // The strict editor API still refuses; the visual editor keeps both.
    expect(() => ScheduleEditing.addMeeting(s, rule: MeetingRule(id: 'x', courseId: 'eng', weekday: 1, startMinute: 600, endMinute: 660, weeks: WeekPattern.range(1, 1))), throwsA(isA<ScheduleConflictException>()));
    final kept = ScheduleEditing.applyEditorDraft(s, courses: s.courses, rules: s.rules);
    expect(OccurrenceResolver(kept).forTeachingWeek(2).where((o) => o.actualDate.weekday == 1).length, 2);
  });

  test('C: a single move keeps originId; only that week changes; all consumers agree', () {
    final s = universitySample();
    final origin = CalendarDate(2026, 9, 14); // week 2 Monday
    final moved = ScheduleEditing.putChange(
      s,
      OccurrenceChange.replace(ruleId: 'calc-mon', originalDate: origin, revision: 1, actualDate: CalendarDate(2026, 9, 15), startMinute: 600, endMinute: 690),
      allowConflicts: true,
    );
    final r = OccurrenceResolver(moved);
    final instance = r.allOccurrences().singleWhere((o) => o.originId == 'calc-mon@2026-09-14');
    expect(instance.actualDate, CalendarDate(2026, 9, 15));
    expect(instance.originalDate, origin);
    expect(instance.startMinute, 600);
    expect(r.forDate(CalendarDate(2026, 9, 21)).singleWhere((o) => o.ruleId == 'calc-mon').startMinute, 540);
    // Changing the series time later must not lose the single change.
    final series = ScheduleEditing.updateMeeting(moved, moved.rules.first.copyWith(startMinute: 500, endMinute: 590), allowConflicts: true);
    final again = OccurrenceResolver(series).allOccurrences().singleWhere((o) => o.originId == 'calc-mon@2026-09-14');
    expect((again.actualDate, again.startMinute), (CalendarDate(2026, 9, 15), 600));
    // Reminder plan consumes the same resolver output.
    final plan = ReminderPlan.fromSchedule(series, const LocalPreferences(remindersEnabled: true));
    expect(plan.events.where((e) => e.originId == 'calc-mon@2026-09-14').isNotEmpty, isTrue);
  }, skip: false);

  test('model rejects rules without any time and invalid explicit ranges', () {
    expect(() => MeetingRule(id: 'r', courseId: 'c', weekday: 1, weeks: WeekPattern.range(1, 2)), throwsArgumentError);
    expect(() => MeetingRule(id: 'r', courseId: 'c', weekday: 1, startMinute: 600, endMinute: 600, weeks: WeekPattern.range(1, 2)), throwsArgumentError);
    expect(() => MeetingRule(id: 'r', courseId: 'c', weekday: 1, startMinute: 1400, endMinute: 1500, weeks: WeekPattern.range(1, 2)), throwsArgumentError);
    expect(() => MeetingRule(id: 'r', courseId: 'c', weekday: 1, startMinute: 600, weeks: WeekPattern.range(1, 2)), throwsArgumentError);
  });

  test('backup: legacy schedules still write v1; university data writes v2 and round-trips', () {
    final legacy = ScheduleSnapshot(
      term: term,
      periods: [PeriodSlot(id: 'p1', label: '第 1 节', startMinute: 480, endMinute: 525, order: 0)],
      courses: [Course(id: 'c', fullName: '语文')],
      rules: [MeetingRule(id: 'r', courseId: 'c', weekday: 2, slotId: 'p1', weeks: WeekPattern.odd(1, 17))],
    );
    final v1 = CsvBackup.encode(legacy);
    expect(v1.split('\r\n').first.contains('图标'), isFalse);
    expect(CsvBackup.decode(v1).rules.single.slotId, 'p1');
    final s = universitySample(revision: 3);
    final v2 = CsvBackup.encode(s);
    expect(v2.split('\r\n').first.contains('图标'), isTrue);
    final back = CsvBackup.decode(v2);
    expect(back.rules.map((r) => (r.id, r.slotId, r.startMinute, r.endMinute, r.weeks.kind)), s.rules.map((r) => (r.id, r.slotId, r.startMinute, r.endMinute, r.weeks.kind)));
    expect(back.courses.first.iconKey, 'calculator');
    expect(OccurrenceResolver(back).allOccurrences().length, OccurrenceResolver(s).allOccurrences().length);
  });

  test('D: authentic v5 database migrates to v6 with backup, identical semantics, idempotent reopen', () async {
    final dir = await Directory.systemTemp.createTemp('r11-mig-');
    final dbPath = '${dir.path}/ruqiclass.db';
    File('test/fixtures/r11_schema_v5_synthetic.v5db').copySync(dbPath);
    expect(SchemaV6Migration.fileUserVersion(dbPath), 5);
    final raw = await databaseFactoryFfi.openDatabase(dbPath, options: OpenDatabaseOptions(readOnly: true));
    final before = await SchemaV6Migration.semanticDigest(raw, includeIcons: false);
    await raw.close();
    final v5Snapshot = await () async {
      // Read with a plain query to compare business content after migration.
      final db = await databaseFactoryFfi.openDatabase(dbPath, options: OpenDatabaseOptions(readOnly: true));
      final rules = await db.query('meeting_rules', orderBy: 'id');
      final changes = await db.query('occurrence_changes', orderBy: 'origin_id');
      final catalog = await db.query('timetables', orderBy: 'created_order');
      await db.close();
      return (rules, changes, catalog);
    }();

    final repo = await SqliteScheduleRepository.open(path: dbPath, factory: databaseFactoryFfi);
    final backups = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.bak')).toList();
    expect(backups, hasLength(1));
    expect(SchemaV6Migration.fileUserVersion(backups.single.path), 5);
    final sha = File('${backups.single.path}.sha256').readAsStringSync().split(' ').first;
    expect(sha, Sha256.hex(backups.single.readAsBytesSync()));
    final audit = (await repo.lastMigration())!;
    expect(audit['from_version'], 5);
    expect(audit['to_version'], 6);
    expect(audit['digest_before'], before);
    expect(audit['digest_after'], before);
    expect(audit['backup_sha256'], sha);

    final state = await repo.loadState();
    expect(state.activeId, 'default');
    expect(state.timetables.map((t) => t.id), ['default', 'grad']);
    final snap = state.snapshot;
    expect(snap.rules.map((r) => r.id).toList(), v5Snapshot.$1.map((r) => r['id']).toList());
    expect(snap.rules.every((r) => !r.hasExplicitTime && r.slotId != null), isTrue);
    expect(snap.effectiveChanges.keys.toSet(), v5Snapshot.$2.map((r) => r['origin_id']).toSet());
    final occurrences = OccurrenceResolver(snap).allOccurrences();
    final moved = occurrences.singleWhere((o) => o.originId == 'r-math-mon@2026-09-14');
    expect((moved.actualDate, moved.startMinute, moved.room), (CalendarDate(2026, 9, 15), 600, '综合楼 404'));
    expect(occurrences.any((o) => o.originId == 'r-math-mon@2026-10-05'), isFalse);
    expect(occurrences.where((o) => o.ruleId == 'r-phy-lab').length, 4);

    // Inactive archived timetable (v5 payload) is still readable and switchable.
    final grad = await repo.readTimetable('grad');
    expect(grad.rules.single.id, 'r-ml');

    // New v6 data can be written next to legacy rules.
    final next = ScheduleEditing.addMeeting(
      snap,
      rule: MeetingRule(id: 'r-seminar', courseId: 'c-phy', weekday: 6, startMinute: 1110, endMinute: 1230, weeks: WeekPattern.custom({2, 9, 10})),
    );
    await repo.save(next);
    await repo.close();

    final reopened = await SqliteScheduleRepository.open(path: dbPath, factory: databaseFactoryFfi);
    final again = await reopened.load();
    expect(again.rules.singleWhere((r) => r.id == 'r-seminar').startMinute, 1110);
    expect(again.rules.length, snap.rules.length + 1);
    final fk = await reopened.switchTimetable('grad');
    expect(fk.snapshot.rules.single.id, 'r-ml');
    await reopened.switchTimetable('default');
    await reopened.close();
    expect(dir.listSync().whereType<File>().where((f) => f.path.endsWith('.bak')).length, 1, reason: 'no repeated migration/backup');
    await dir.delete(recursive: true);
  });

  test('E: first launch creates v6 without demo data and keeps committed free-time courses', () async {
    final dir = await Directory.systemTemp.createTemp('r11-new-');
    final dbPath = '${dir.path}/ruqiclass.db';
    final repo = await SqliteScheduleRepository.open(path: dbPath, factory: databaseFactoryFfi);
    final empty = await repo.load();
    expect(empty.courses, isEmpty);
    expect(empty.rules, isEmpty);
    final draft = ScheduleEditing.applyEditorDraft(
      ScheduleSnapshot(term: term, revision: empty.revision),
      courses: [Course(id: 'c1', fullName: '程序设计', iconKey: 'code')],
      rules: [MeetingRule(id: 'r1', courseId: 'c1', weekday: 2, startMinute: 485, endMinute: 575, weeks: WeekPattern.range(1, 16))],
    );
    await repo.save(draft);
    await repo.close();
    final reopened = await SqliteScheduleRepository.open(path: dbPath, factory: databaseFactoryFfi);
    final s = await reopened.load();
    expect(s.courses.single.iconKey, 'code');
    expect(s.rules.single.slotId, isNull);
    expect(await reopened.lastMigration(), isNotNull);
    await reopened.close();
    expect(dir.listSync().where((f) => f.path.endsWith('.bak')), isEmpty);
    await dir.delete(recursive: true);
  });

  test('AI tools: legacy slot_id contract unchanged; start/end creates a free-time meeting via the gateway draft', () {
    // The AI path keeps its existing policy of refusing conflicting drafts.
    final base = universitySample();
    final s = ScheduleSnapshot(term: base.term, courses: base.courses, rules: base.rules.where((r) => r.id != 'eng-mon-even').toList());
    final draft = AiScheduleActions.preview(s, [
      {'type': 'add_meeting', 'course_id': 'eng', 'weekday': 4, 'start': '19:00', 'end': '20:35', 'weeks': [1, 2, 3]},
    ], 'req1');
    final added = draft.snapshot.rules.singleWhere((r) => r.courseId == 'eng' && r.weekday == 4);
    expect((added.slotId, added.startMinute, added.endMinute), (null, 1140, 1235));
    expect(s.rules.length, 3, reason: 'preview never writes the source snapshot');
    expect(() => AiScheduleActions.preview(s, [
      {'type': 'add_meeting', 'course_id': 'eng', 'weekday': 4, 'slot_id': 'nope', 'weeks': [1]},
    ], 'req2'), throwsA(isA<AiActionException>()));
    final moved = AiScheduleActions.preview(s, [
      {'type': 'update_meeting', 'rule_id': 'calc-fri', 'start': '14:00', 'end': '16:00'},
    ], 'req3');
    final fri = moved.snapshot.rules.singleWhere((r) => r.id == 'calc-fri');
    expect((fri.startMinute, fri.endMinute), (840, 960));
    expect(fri.weeks.weeksThrough(18).toList(), [3, 5, 7]);
    expect(moved.snapshot.rules.singleWhere((r) => r.id == 'calc-mon').startMinute, 540);
  });
}
