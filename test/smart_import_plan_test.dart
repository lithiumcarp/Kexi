import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/csv_import.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';
import 'package:ruqiclass_p0/importing/import_document.dart';
import 'package:ruqiclass_p0/importing/import_plan.dart';

import 'csv_import_test.dart' show fixture;

void main() {
  var counter = 0;
  String id(String prefix) => '$prefix-${counter++}';
  SmartImportRow row({
    String periods = '1-2',
    String weeks = '4、7-11',
    String room = 'A101',
    int? start,
    int? end,
    CalendarDate? date,
  }) => SmartImportRow(
    course: CsvCourseRow(
      line: 2,
      name: '数学',
      weekday: '1',
      periods: periods,
      weeks: weeks,
      room: room,
    ),
    startMinute: start,
    endMinute: end,
    date: date,
    sourceKey: 'math',
  );
  SmartImportPlan plan(
    ScheduleSnapshot base,
    List<SmartImportRow> rows, {
    List<Map<String, dynamic>> previous = const [],
    Set<int> updateRows = const {},
  }) => SmartImportPlanner.plan(
    current: base,
    rows: rows,
    term: fixture().term!,
    periods: fixture().periods,
    newId: id,
    previous: previous,
    updateRows: updateRows,
  );
  test(
    'split source rule mixed weeks uses saved periods without filling gaps',
    () {
      final result = plan(fixture(), [row()]);
      expect(result.canCommit, isTrue);
      expect(result.draft.rules.length, 2);
      final weeks = result.draft.rules.first.weeks.weeksThrough(20).toList();
      expect(weeks, [4, 7, 8, 9, 10, 11]);
      expect(result.provenance.single['ruleIds'], hasLength(2));
    },
  );
  test('clock intervals preserve exact forty minute time without changing school slots', () {
    final result = plan(fixture(), [
      row(periods: '', weeks: '1-2', start: 715, end: 755),
    ]);
    expect(result.canCommit, isTrue);
    expect(
      result.draft.periods,
      fixture().periods.map((p) => p).toList().isEmpty ? isEmpty : hasLength(4),
    );
    expect(result.draft.additions.length, 2);
    expect(
      OccurrenceResolver(result.draft)
          .allOccurrences()
          .map((r) => r.endMinute - r.startMinute),
      everyElement(40),
    );
  });
  test('explicit dated course keeps its real date and needs no fabricated teaching week', () {
    final result = plan(fixture(), [
      row(
        periods: '',
        weeks: '',
        start: 480,
        end: 520,
        date: CalendarDate(2026, 11, 1),
      ),
    ]);
    expect(result.canCommit, isTrue);
    expect(result.draft.additions.single.actualDate, CalendarDate(2026, 11, 1));
  });
  test('reimport skips duplicates and update preserves identifiers and unrelated data', () {
    final first = plan(fixture(), [row()]);
    final duplicate = plan(first.draft, [row()], previous: first.provenance);
    expect(duplicate.rows.single.duplicate, isTrue);
    expect(duplicate.canCommit, isFalse);
    final preview = plan(first.draft, [
      row(room: 'B202'),
    ], previous: first.provenance);
    expect(preview.rows.single.canUpdate, isTrue);
    expect(preview.canCommit, isFalse);
    final update = plan(
      first.draft,
      [row(room: 'B202')],
      previous: first.provenance,
      updateRows: {0},
    );
    expect(update.canCommit, isTrue);
    expect(update.updatedRows, 1);
    expect(
      update.draft.rules.map((r) => r.id),
      first.draft.rules.map((r) => r.id),
    );
    expect(
      OccurrenceResolver(update.draft).allOccurrences().map((r) => r.room),
      everyElement('B202'),
    );
  });
  test('invalid and conflicting rows cannot commit and excluded invalid row stays visible', () {
    final bad = row(periods: '99');
    expect(plan(fixture(), [bad]).canCommit, isFalse);
    final conflict = row().copyWith(
      course: row().course.copyWith(name: '另一门课'),
    );
    expect(plan(fixture(), [row(), conflict]).canCommit, isFalse);
    final excluded = bad.copyWith(included: false);
    final result = plan(fixture(), [row(), excluded]);
    expect(result.canCommit, isTrue);
    expect(result.rows.length, 2);
  });
  test('partial duplicates retain provenance for both old and new periods', () {
    final first = plan(fixture(), [row(periods: '1', weeks: '1-2')]);
    final next = plan(first.draft, [row(weeks: '1-2')]);
    expect(next.canCommit, isTrue);
    expect(next.addedMeetings, 1);
    expect(next.draft.rules.length, 2);
    expect(next.provenance.single['ruleIds'], hasLength(2));
    final repeat = plan(next.draft, [row(weeks: '1-2')]);
    expect(repeat.rows.single.duplicate, isTrue);
    expect(repeat.provenance.single['ruleIds'], hasLength(2));
  });
  test('mutually exclusive weeks are allowed and actual overlaps identify both rows', () {
    final a = row(periods: '1', weeks: '1-2');
    final b = a.copyWith(
      course: a.course.copyWith(name: '英语', weeks: '3-4'),
    );
    expect(plan(fixture(), [a, b]).canCommit, isTrue);
    final overlapping = plan(fixture(), [
      a,
      b.copyWith(course: b.course.copyWith(weeks: '2-4')),
    ]);
    expect(overlapping.canCommit, isFalse);
    expect(
      overlapping.rows.every((r) => r.issues.any((s) => s.contains('冲突'))),
      isTrue,
    );
  });
  test(
    'unknown weeks and incomplete or reversed clocks never create courses',
    () {
      for (final invalid in [
        row(weeks: ''),
        row(periods: '', start: 480),
        row(periods: '', start: 520, end: 480),
        row(periods: '', start: 1430, end: 1450),
      ]) {
        final result = plan(fixture(), [invalid]);
        expect(result.canCommit, isFalse);
        expect(result.rows.single.issues, isNotEmpty);
        expect(result.draft.courses, isEmpty);
        expect(result.draft.rules, isEmpty);
        expect(result.draft.additions, isEmpty);
      }
    },
  );
  test('unrelated changes survive append and selected updates preserve instance overrides', () {
    final first = plan(fixture(), [row(periods: '1', weeks: '1-2')]);
    final change = OccurrenceChange.replace(
      ruleId: first.draft.rules.single.id,
      originalDate: first.draft.term!.firstMonday,
      revision: 1,
      roomOverride: '单次地点',
    );
    final modified = ScheduleSnapshot(
      term: first.draft.term,
      periods: first.draft.periods,
      courses: first.draft.courses,
      rules: first.draft.rules,
      changes: [change],
    );
    final update = plan(
      modified,
      [row(periods: '1', weeks: '1-2', room: 'B202')],
      previous: first.provenance,
      updateRows: {0},
    );
    expect(update.canCommit, isTrue);
    expect(update.draft.changes.single, same(change));
    expect(
      OccurrenceResolver(update.draft).allOccurrences().map((o) => o.room),
      ['单次地点', 'B202'],
    );
    final other = row(periods: '2', weeks: '3').copyWith(
      course: row(periods: '2', weeks: '3').course.copyWith(name: '物理'),
    );
    final append = plan(modified, [other]);
    expect(append.canCommit, isTrue);
    expect(append.draft.changes.single, same(change));
    expect(append.draft.rules.first, same(modified.rules.first));
  });
  test('update that removes an original changed occurrence is blocked without deleting it', () {
    final first = plan(fixture(), [row(periods: '1', weeks: '1-2')]);
    final change = OccurrenceChange.cancel(
      ruleId: first.draft.rules.single.id,
      originalDate: first.draft.term!.firstMonday,
      revision: 1,
    );
    final modified = ScheduleSnapshot(
      term: first.draft.term,
      periods: first.draft.periods,
      courses: first.draft.courses,
      rules: first.draft.rules,
      changes: [change],
    );
    final result = plan(
      modified,
      [row(periods: '1', weeks: '2')],
      previous: first.provenance,
      updateRows: {0},
    );
    expect(result.canCommit, isFalse);
    expect(result.rows.single.issues.join(), contains('单次'));
    expect(result.draft.rules.single, same(modified.rules.single));
    expect(result.draft.changes.single, same(change));
  });
  test('ambiguous same name courses require a concrete reuse selection', () {
    final base = ScheduleSnapshot(
      term: fixture().term,
      periods: fixture().periods,
      courses: [
        Course(id: 'one', fullName: '数学'),
        Course(id: 'two', fullName: '数学'),
      ],
    );
    final ambiguous = plan(base, [row()]);
    expect(ambiguous.canCommit, isFalse);
    expect(ambiguous.rows.single.issues.join(), contains('同名'));
    final chosen = row().copyWith(
      course: row().course.copyWith(reuseCourseId: 'two'),
    );
    final selected = plan(base, [chosen]);
    expect(selected.canCommit, isTrue);
    expect(selected.draft.courses, hasLength(2));
    expect(selected.draft.rules.every((r) => r.courseId == 'two'), isTrue);
  });
  test(
    'clock duplicates and updates retain independent IDs and exact time',
    () {
      final clock = row(periods: '', weeks: '1-2', start: 715, end: 755);
      final first = plan(fixture(), [clock]);
      final duplicate = plan(first.draft, [clock]);
      expect(duplicate.rows.single.duplicate, isTrue);
      expect(duplicate.provenance.single['additionIds'], hasLength(2));
      final update = plan(
        first.draft,
        [clock.copyWith(startMinute: 720, endMinute: 760)],
        previous: first.provenance,
        updateRows: {0},
      );
      expect(update.canCommit, isTrue);
      expect(
        update.draft.additions.map((a) => a.id),
        first.draft.additions.map((a) => a.id),
      );
      expect(
        update.draft.additions.map((a) => a.startMinute),
        everyElement(720),
      );
      expect(
        update.draft.periods.map((p) => (p.id, p.startMinute, p.endMinute)),
        first.draft.periods.map((p) => (p.id, p.startMinute, p.endMinute)),
      );
    },
  );
  test(
    'excluded source errors remain visible without blocking valid input',
    () {
      final excluded = row(periods: '99')
          .copyWith(included: false, issues: ['无法识别']);
      final result = plan(fixture(), [row(), excluded]);
      expect(result.canCommit, isTrue);
      expect(result.rows.last.issues, isEmpty);
      expect(result.rows.last.input.issues, ['无法识别']);
    },
  );
  test(
    'expanded occurrence and row limits block whole rows without partial state',
    () {
      final term = TeachingTerm(
        id: 'long',
        firstMonday: fixture().term!.firstMonday,
        totalWeeks: 3000,
      );
      final result = SmartImportPlanner.plan(
        current: fixture(),
        rows: [row(weeks: '1-3000')],
        term: term,
        periods: fixture().periods,
        newId: id,
      );
      expect(result.canCommit, isFalse);
      expect(result.rows.single.issues.join(), contains('5000'));
      expect(result.draft.courses, isEmpty);
      expect(result.draft.rules, isEmpty);
      final tooMany = plan(fixture(), List.generate(501, (_) => row()));
      expect(tooMany.canCommit, isFalse);
      expect(tooMany.draft.rules, isEmpty);
    },
  );
  test(
    'a fresh target uses confirmed configuration and preserves its revision',
    () {
      final result = plan(ScheduleSnapshot(revision: 8), [row()]);
      expect(result.canCommit, isTrue);
      expect(result.draft.term!.firstMonday, fixture().term!.firstMonday);
      expect(result.draft.term!.totalWeeks, fixture().term!.totalWeeks);
      expect(
        result.draft.periods.map((p) => (p.id, p.startMinute, p.endMinute)),
        fixture().periods.map((p) => (p.id, p.startMinute, p.endMinute)),
      );
      expect(result.draft.revision, 8);
    },
  );
  test(
    'repeated history for the same IDs is one candidate regardless of order',
    () {
      final first = plan(fixture(), [row()]);
      final update = plan(
        first.draft,
        [row(room: 'B202')],
        previous: first.provenance,
        updateRows: {0},
      );
      for (final history in [
        [...first.provenance, ...update.provenance],
        [...update.provenance, ...first.provenance],
      ]) {
        final next = plan(
          update.draft,
          [row(room: 'C303')],
          previous: history,
          updateRows: {0},
        );
        expect(next.canCommit, isTrue);
        expect(
          next.draft.rules.map((r) => r.id),
          first.draft.rules.map((r) => r.id),
        );
      }
    },
  );
  test('two rows cannot silently overwrite the same old arrangement', () {
    final first = plan(fixture(), [row()]);
    final result = plan(
      first.draft,
      [row(room: 'B202'), row(room: 'C303')],
      previous: first.provenance,
      updateRows: {0, 1},
    );
    expect(result.canCommit, isFalse);
    expect(result.rows.last.issues.join(), contains('多行'));
    expect(
      OccurrenceResolver(result.draft).allOccurrences().map((o) => o.room),
      everyElement('B202'),
    );
  });
  test(
    'reliable source identifiers take priority over a similar clock identity',
    () {
      final a = row(
        periods: '',
        weeks: '1',
        start: 715,
        end: 755,
      ).copyWith(sourceKey: 'uid:a');
      final b = row(
        periods: '',
        weeks: '1',
        start: 800,
        end: 840,
      ).copyWith(sourceKey: 'uid:b');
      final first = plan(fixture(), [a, b]);
      final update = plan(
        first.draft,
        [a.copyWith(course: a.course.copyWith(room: 'B202'))],
        previous: first.provenance,
        updateRows: {0},
      );
      expect(update.canCommit, isTrue);
      expect(
        update.draft.additions.map((o) => o.id).toSet(),
        first.draft.additions.map((o) => o.id).toSet(),
      );
    },
  );
  test(
    'huge source week ranges are rejected before unbounded normalization',
    () {
      final term = TeachingTerm(
        id: 'huge',
        firstMonday: fixture().term!.firstMonday,
        totalWeeks: 1000000000,
      );
      final result = SmartImportPlanner.plan(
        current: ScheduleSnapshot(),
        rows: [row(weeks: '1-1000000000')],
        term: term,
        periods: fixture().periods,
        newId: id,
      );
      expect(result.canCommit, isFalse);
      expect(result.rows.single.issues.join(), contains('5000'));
      expect(result.draft.rules, isEmpty);
    },
  );
}
