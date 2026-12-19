// Pure editor semantics: single vs series edits, identity across cross-day
// moves, week edits guarded against orphaning single changes, lanes.
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';
import 'package:ruqiclass_p0/r11/day_editor.dart';

void main() {
  final term = TeachingTerm(id: 't', firstMonday: CalendarDate(2026, 9, 7), totalWeeks: 18);
  final base = ScheduleSnapshot(
    term: term,
    courses: [Course(id: 'c', fullName: '线性代数'), Course(id: 'd', fullName: '英语')],
    rules: [
      MeetingRule(id: 'r', courseId: 'c', weekday: 1, startMinute: 540, endMinute: 630, weeks: WeekPattern.range(1, 18)),
      MeetingRule(id: 's', courseId: 'd', weekday: 1, startMinute: 600, endMinute: 660, weeks: WeekPattern.range(1, 18)),
    ],
  );
  final d0 = EditorDraft(base.courses, base.rules, base.changes);
  ResolvedOccurrence occ(EditorDraft d, String origin) =>
      OccurrenceResolver(DayEditorOps.snapshotOf(base, d)).allOccurrences().singleWhere((o) => o.originId == origin);

  test('single cross-day move keeps origin identity and only touches that week', () {
    final o = occ(d0, 'r@2026-09-14');
    final d1 = DayEditorOps.retime(base, d0, o, scope: EditScope.single, start: 840, end: 930, dayShift: 2);
    final moved = occ(d1, 'r@2026-09-14');
    expect((moved.actualDate, moved.startMinute, moved.originalDate), (CalendarDate(2026, 9, 16), 840, CalendarDate(2026, 9, 14)));
    expect(occ(d1, 'r@2026-09-21').actualDate, CalendarDate(2026, 9, 21));
    // Moving it again bumps the change revision instead of duplicating it.
    final d2 = DayEditorOps.retime(base, d1, moved, scope: EditScope.single, start: 900, end: 990);
    expect(d2.changes.where((c) => c.originId == 'r@2026-09-14').single.revision, 2);
    expect(occ(d2, 'r@2026-09-14').actualDate, CalendarDate(2026, 9, 16), reason: 'same-day retime keeps the moved date');
  });

  test('series move changes the rule; weekday change blocked while single changes exist', () {
    final o = occ(d0, 'r@2026-09-14');
    final series = DayEditorOps.retime(base, d0, o, scope: EditScope.series, start: 480, end: 570, dayShift: 1);
    final rule = series.rules.singleWhere((r) => r.id == 'r');
    expect((rule.weekday, rule.startMinute, rule.slotId), (2, 480, null));
    final withChange = DayEditorOps.remove(d0, o, EditScope.single);
    expect(() => DayEditorOps.retime(base, withChange, occ(withChange, 'r@2026-09-21'), scope: EditScope.series, start: 480, end: 570, dayShift: 1), throwsStateError);
    // Same-weekday series retime keeps the single cancel attached.
    final kept = DayEditorOps.retime(base, withChange, occ(withChange, 'r@2026-09-21'), scope: EditScope.series, start: 480, end: 570);
    expect(OccurrenceResolver(DayEditorOps.snapshotOf(base, kept)).allOccurrences().any((x) => x.originId == 'r@2026-09-14'), isFalse);
  });

  test('weeks edit cannot orphan a single change; duplicate creates a new rule ID', () {
    final o = occ(d0, 'r@2026-09-14'); // week 2
    final cancelled = DayEditorOps.remove(d0, o, EditScope.single);
    expect(() => DayEditorOps.setWeeksChecked(term, cancelled, 'r', WeekPattern.odd(1, 17)), throwsStateError);
    final even = DayEditorOps.setWeeksChecked(term, cancelled, 'r', WeekPattern.even(2, 18));
    expect(even.rules.singleWhere((r) => r.id == 'r').weeks.kind, WeekPatternKind.even);
    final copy = DayEditorOps.duplicate(base, d0, 'r', 'r-copy');
    final c = copy.rules.singleWhere((r) => r.id == 'r-copy');
    expect((c.courseId, c.startMinute, c.endMinute), ('c', 640, 730));
    expect(() => DayEditorOps.retime(base, d0, o, scope: EditScope.series, start: 600, end: 610), throwsStateError, reason: 'min 15 minutes');
  });

  test('overlapping occurrences are laid out side by side, never hidden', () {
    final day = OccurrenceResolver(base).forDate(CalendarDate(2026, 9, 14));
    final lanes = DayEditorOps.lanes(day);
    expect(lanes.values.map((v) => v.$2).toSet(), {2});
    expect(lanes.values.map((v) => v.$1).toSet(), {0, 1});
  });
}
