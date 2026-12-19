import 'calendar.dart';
import 'models.dart';
import 'occurrence_resolver.dart';

class ScheduleConflictException implements Exception {
  const ScheduleConflictException(this.conflicts);

  final List<OccurrenceConflict> conflicts;

  @override
  String toString() {
    final first = conflicts.first;
    return '${first.actualDate.iso}: ${first.first.title} and '
        '${first.second.title} overlap';
  }
}

/// Produces coherent drafts at the caller's revision. Persistence remains a
/// separate repository transaction and never publishes a failed draft.
class ScheduleEditing {
  const ScheduleEditing._();

  static ScheduleSnapshot appendMeetings(
    ScheduleSnapshot current, {
    required List<Course> courses,
    required List<MeetingRule> rules,
  }) => _checked(
    _copy(
      current,
      courses: [...current.courses, ...courses],
      rules: [...current.rules, ...rules],
    ),
  );

  static ScheduleSnapshot initialize({
    required TeachingTerm term,
    required List<PeriodSlot> periods,
    int revision = 0,
  }) => _checked(
    ScheduleSnapshot(term: term, periods: periods, revision: revision),
  );

  static ScheduleSnapshot addMeeting(
    ScheduleSnapshot current, {
    required MeetingRule rule,
    Course? newCourse,
    bool allowConflicts = false,
  }) {
    if (current.rules.any((item) => item.id == rule.id)) {
      throw StateError('Arrangement ID already exists: ${rule.id}');
    }
    if (newCourse != null &&
        current.courses.any((item) => item.id == newCourse.id)) {
      throw StateError('Course ID already exists: ${newCourse.id}');
    }
    return _checked(
      _copy(
        current,
        courses: [...current.courses, ?newCourse],
        rules: [...current.rules, rule],
      ),
      allowConflicts: allowConflicts,
    );
  }

  static ScheduleSnapshot updateMeeting(
    ScheduleSnapshot current,
    MeetingRule rule, {
    bool allowConflicts = false,
  }) {
    if (!current.rules.any((item) => item.id == rule.id)) {
      throw StateError('Arrangement does not exist: ${rule.id}');
    }
    return _checked(
      _copy(
        current,
        rules: [
          for (final item in current.rules)
            if (item.id == rule.id) rule else item,
        ],
      ),
      allowConflicts: allowConflicts,
    );
  }

  static ScheduleSnapshot removeMeeting(
    ScheduleSnapshot current,
    String ruleId,
  ) {
    if (!current.rules.any((item) => item.id == ruleId)) {
      throw StateError('Arrangement does not exist: $ruleId');
    }
    return _checked(
      _copy(
        current,
        rules: current.rules.where((item) => item.id != ruleId).toList(),
        changes: current.changes
            .where((item) => item.ruleId != ruleId)
            .toList(),
      ),
    );
  }

  static ScheduleSnapshot updateCourse(
    ScheduleSnapshot current,
    Course course,
  ) {
    if (!current.courses.any((item) => item.id == course.id)) {
      throw StateError('Course does not exist: ${course.id}');
    }
    return _checked(
      _copy(
        current,
        courses: [
          for (final item in current.courses)
            if (item.id == course.id) course else item,
        ],
      ),
    );
  }

  static ScheduleSnapshot removeCourse(
    ScheduleSnapshot current,
    String courseId,
  ) {
    if (!current.courses.any((item) => item.id == courseId)) {
      throw StateError('Course does not exist: $courseId');
    }
    if (current.rules.any((item) => item.courseId == courseId) ||
        current.additions.any((item) => item.courseId == courseId)) {
      throw StateError('请先删除这门课程的安排和单次补课');
    }
    return _checked(
      _copy(
        current,
        courses: current.courses.where((item) => item.id != courseId).toList(),
      ),
    );
  }

  static ScheduleSnapshot putChange(
    ScheduleSnapshot current,
    OccurrenceChange change, {
    bool allowConflicts = false,
  }) {
    final old = current.effectiveChanges[change.originId];
    if (old != null && change.revision <= old.revision) {
      throw StateError('Single-class revision must increase');
    }
    return _checked(
      _copy(
        current,
        changes: [
          for (final item in current.changes)
            if (item.originId != change.originId) item,
          change,
        ],
      ),
      allowConflicts: allowConflicts,
    );
  }

  /// Commits a visual-editor draft: course catalog, rules and single changes
  /// are replaced together at the caller's revision. Time conflicts are kept
  /// (shown side by side with a warning) and never auto-delete a course.
  /// Changes whose original occurrence no longer exists are rejected by
  /// validation instead of being silently dropped.
  static ScheduleSnapshot applyEditorDraft(
    ScheduleSnapshot current, {
    required List<Course> courses,
    required List<MeetingRule> rules,
    List<OccurrenceChange>? changes,
    List<AddedOccurrence>? additions,
  }) {
    final draft = _copy(
      current,
      courses: courses,
      rules: rules,
      changes: changes,
      additions: additions,
    );
    draft.validate();
    return draft;
  }

  static ScheduleSnapshot removeChange(
    ScheduleSnapshot current,
    String originId,
  ) => _checked(
    _copy(
      current,
      changes: current.changes
          .where((item) => item.originId != originId)
          .toList(),
    ),
  );

  static ScheduleSnapshot addMakeup(
    ScheduleSnapshot current,
    AddedOccurrence addition,
  ) => _checked(_copy(current, additions: [...current.additions, addition]));

  static ScheduleSnapshot updateMakeup(
    ScheduleSnapshot current,
    AddedOccurrence addition,
  ) {
    if (!current.additions.any((item) => item.id == addition.id)) {
      throw StateError('Make-up class does not exist: ${addition.id}');
    }
    return _checked(
      _copy(
        current,
        additions: [
          for (final item in current.additions)
            if (item.id == addition.id) addition else item,
        ],
      ),
    );
  }

  static ScheduleSnapshot removeMakeup(ScheduleSnapshot current, String id) {
    if (!current.additions.any((item) => item.id == id)) {
      throw StateError('Make-up class does not exist: $id');
    }
    return _checked(
      _copy(
        current,
        additions: current.additions.where((item) => item.id != id).toList(),
      ),
    );
  }

  static ScheduleSnapshot updatePeriods(
    ScheduleSnapshot current,
    List<PeriodSlot> periods,
  ) => _checked(_copy(current, periods: periods));

  static ScheduleSnapshot updateTermWeeks(ScheduleSnapshot current, int weeks) {
    final term = current.term;
    if (term == null) throw StateError('请先设置校历');
    return updateCalendar(
      current,
      firstMonday: term.firstMonday,
      totalWeeks: weeks,
    );
  }

  static ScheduleSnapshot updateCalendar(
    ScheduleSnapshot current, {
    required CalendarDate firstMonday,
    required int totalWeeks,
  }) {
    final weeks = totalWeeks;
    if (weeks < 1 || weeks > 60) throw ArgumentError('总教学周数请填写 1–60');
    final term = current.term;
    if (term == null) throw StateError('请先设置校历');
    if (current.rules.any((rule) => rule.weeks.endWeek > weeks)) {
      throw StateError('已有课程安排超出第 $weeks 周。请先在课程管理中调整这些课程的有效教学周，再缩短学期。');
    }
    final nextTerm = TeachingTerm(
      id: term.id,
      firstMonday: firstMonday,
      totalWeeks: weeks,
    );
    for (final change in current.effectiveChanges.values) {
      final rule = current.rules.singleWhere((r) => r.id == change.ruleId);
      final week = nextTerm.weekOf(change.originalDate);
      if (week == null ||
          rule.weekday != change.originalDate.weekday ||
          !rule.weeks.contains(week)) {
        throw StateError(
          '${change.originalDate.iso} 的停课或调课在新校历中没有对应的原课程。请先在课程管理中处理该单次变动，再调整校历。',
        );
      }
    }
    return _checked(_copy(current, term: nextTerm));
  }

  static ScheduleSnapshot _copy(
    ScheduleSnapshot current, {
    TeachingTerm? term,
    List<PeriodSlot>? periods,
    List<Course>? courses,
    List<MeetingRule>? rules,
    List<OccurrenceChange>? changes,
    List<AddedOccurrence>? additions,
  }) => ScheduleSnapshot(
    term: term ?? current.term,
    periods: periods ?? current.periods,
    courses: courses ?? current.courses,
    rules: rules ?? current.rules,
    changes: changes ?? current.changes,
    additions: additions ?? current.additions,
    revision: current.revision,
  );

  static ScheduleSnapshot _checked(
    ScheduleSnapshot draft, {
    bool allowConflicts = false,
  }) {
    final resolver = OccurrenceResolver(draft);
    if (allowConflicts) return draft;
    final conflicts = resolver.findConflicts();
    if (conflicts.isNotEmpty) throw ScheduleConflictException(conflicts);
    return draft;
  }
}
