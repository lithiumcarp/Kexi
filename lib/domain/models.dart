import 'calendar.dart';

class TeachingTerm {
  TeachingTerm({
    required this.id,
    required this.firstMonday,
    required this.totalWeeks,
  }) {
    if (id.trim().isEmpty) throw ArgumentError.value(id, 'id');
    if (firstMonday.weekday != DateTime.monday) {
      throw ArgumentError.value(firstMonday, 'firstMonday', 'Must be Monday');
    }
    if (totalWeeks < 1) throw ArgumentError.value(totalWeeks, 'totalWeeks');
  }

  final String id;
  final CalendarDate firstMonday;
  final int totalWeeks;

  int? weekOf(CalendarDate date) {
    final days = date.daysSince(firstMonday);
    if (days < 0 || days >= totalWeeks * 7) return null;
    return days ~/ 7 + 1;
  }

  CalendarDate mondayOfWeek(int week) {
    if (week < 1 || week > totalWeeks) {
      throw RangeError.range(week, 1, totalWeeks, 'week');
    }
    return firstMonday.addDays((week - 1) * 7);
  }

  CalendarDate get lastDate => firstMonday.addDays(totalWeeks * 7 - 1);
}

class TimeRange {
  TimeRange(this.startMinute, this.endMinute) {
    if (startMinute < 0 ||
        startMinute >= 1440 ||
        endMinute <= startMinute ||
        endMinute > 1440) {
      throw ArgumentError('Invalid school time range: $startMinute–$endMinute');
    }
  }

  final int startMinute;
  final int endMinute;
  int get durationMinutes => endMinute - startMinute;
}

enum SchoolSession { earlyReading, morning, afternoon, eveningStudy }

class PeriodSlot extends TimeRange {
  PeriodSlot({
    required this.id,
    required this.label,
    required int startMinute,
    required int endMinute,
    required this.order,
    this.session,
  }) : super(startMinute, endMinute) {
    if (id.trim().isEmpty) throw ArgumentError.value(id, 'id');
    if (label.trim().isEmpty) throw ArgumentError.value(label, 'label');
    if (order < 0) throw ArgumentError.value(order, 'order');
  }

  final String id;
  final String label;
  final int order;
  // Null keeps legacy rows intact; the editor infers their former AM/PM group.
  final SchoolSession? session;
}

List<TimeRange> generatePeriods({
  required int firstStartMinute,
  required int lessonMinutes,
  required int breakMinutes,
  required int count,
}) {
  if (count < 1 || lessonMinutes < 1 || breakMinutes < 0) {
    throw ArgumentError('Count and lesson duration must be positive');
  }
  final periods = <TimeRange>[];
  var start = firstStartMinute;
  for (var i = 0; i < count; i++) {
    final end = start + lessonMinutes;
    periods.add(TimeRange(start, end));
    start = end + breakMinutes;
  }
  return List.unmodifiable(periods);
}

List<(String, String)> findPeriodOverlaps(List<PeriodSlot> periods) {
  final overlaps = <(String, String)>[];
  for (var i = 0; i < periods.length; i++) {
    for (var j = i + 1; j < periods.length; j++) {
      final a = periods[i];
      final b = periods[j];
      if (a.startMinute < b.endMinute && b.startMinute < a.endMinute) {
        overlaps.add((a.id, b.id));
      }
    }
  }
  return overlaps;
}

enum WeekPatternKind { range, odd, even, custom }

class WeekPattern {
  WeekPattern._(this.kind, this.startWeek, this.endWeek, this.customWeeks);

  factory WeekPattern.range(int start, int end) =>
      WeekPattern._checked(WeekPatternKind.range, start, end);
  factory WeekPattern.odd(int start, int end) =>
      WeekPattern._checked(WeekPatternKind.odd, start, end);
  factory WeekPattern.even(int start, int end) =>
      WeekPattern._checked(WeekPatternKind.even, start, end);

  factory WeekPattern._checked(WeekPatternKind kind, int start, int end) {
    if (start < 1 || end < start) {
      throw ArgumentError('Invalid teaching week range: $start–$end');
    }
    return WeekPattern._(kind, start, end, const []);
  }

  factory WeekPattern.custom(Set<int> weeks) {
    if (weeks.isEmpty || weeks.any((week) => week < 1)) {
      throw ArgumentError.value(weeks, 'weeks');
    }
    final sorted = weeks.toList()..sort();
    return WeekPattern._(
      WeekPatternKind.custom,
      sorted.first,
      sorted.last,
      List.unmodifiable(sorted),
    );
  }

  final WeekPatternKind kind;
  final int startWeek;
  final int endWeek;
  final List<int> customWeeks;

  bool contains(int week) {
    if (week < startWeek || week > endWeek) return false;
    return switch (kind) {
      WeekPatternKind.range => true,
      WeekPatternKind.odd => week.isOdd,
      WeekPatternKind.even => week.isEven,
      WeekPatternKind.custom => customWeeks.contains(week),
    };
  }

  Iterable<int> weeksThrough(int totalWeeks) sync* {
    for (var week = startWeek; week <= endWeek && week <= totalWeeks; week++) {
      if (contains(week)) yield week;
    }
  }
}

class Course {
  Course({
    required this.id,
    required this.fullName,
    this.shortName,
    this.teacher,
    this.room,
    this.colorValue,
    this.iconKey,
  }) {
    if (id.trim().isEmpty || fullName.trim().isEmpty) {
      throw ArgumentError('Course ID and full name are required');
    }
    if (iconKey != null && !_iconKeyPattern.hasMatch(iconKey!)) {
      throw ArgumentError.value(iconKey, 'iconKey');
    }
  }

  static final _iconKeyPattern = RegExp(r'^[a-z0-9][a-z0-9_-]{0,47}$');

  final String id;
  final String fullName;
  final String? shortName;
  final String? teacher;
  final String? room;
  final int? colorValue;

  /// Optional subject icon asset key (schema v6). Unknown or missing keys fall
  /// back to the generic subject icon at render time; never a load failure.
  final String? iconKey;

  Course copyWith({
    String? fullName,
    String? shortName,
    String? teacher,
    String? room,
    int? colorValue,
    String? iconKey,
    bool clearIcon = false,
  }) => Course(
    id: id,
    fullName: fullName ?? this.fullName,
    shortName: shortName ?? this.shortName,
    teacher: teacher ?? this.teacher,
    room: room ?? this.room,
    colorValue: colorValue ?? this.colorValue,
    iconKey: clearIcon ? null : (iconKey ?? this.iconKey),
  );
}

/// One recurring meeting of a course. Since schema v6 a rule either points to
/// a school [PeriodSlot] (legacy/secondary-school mode) or carries an explicit
/// university time range. Explicit valid times win over the slot; a rule with
/// neither is a data error, never silently given a fabricated time.
class MeetingRule {
  MeetingRule({
    required this.id,
    required this.courseId,
    required this.weekday,
    this.slotId,
    required this.weeks,
    this.teacherOverride,
    this.roomOverride,
    this.startMinute,
    this.endMinute,
  }) {
    if (id.trim().isEmpty || courseId.trim().isEmpty) {
      throw ArgumentError('Rule and course IDs are required');
    }
    if (slotId != null && slotId!.trim().isEmpty) {
      throw ArgumentError('Slot ID cannot be blank');
    }
    if ((startMinute == null) != (endMinute == null)) {
      throw ArgumentError('Explicit start and end must be set together');
    }
    if (startMinute != null) {
      // 0 <= start < end <= 1440; cross-midnight needs a separate model.
      TimeRange(startMinute!, endMinute!);
    }
    if (slotId == null && startMinute == null) {
      throw ArgumentError('Rule needs a period slot or an explicit time');
    }
    if (weekday < 1 || weekday > 7) {
      throw RangeError.range(weekday, 1, 7, 'weekday');
    }
  }

  final String id;
  final String courseId;
  final int weekday;

  /// Legacy period reference. Null for free-time (university) meetings.
  final String? slotId;
  final WeekPattern weeks;
  final String? teacherOverride;
  final String? roomOverride;
  final int? startMinute;
  final int? endMinute;

  bool get hasExplicitTime => startMinute != null;

  /// Public time resolution order: explicit time, then the referenced slot.
  TimeRange? timeWith(Map<String, PeriodSlot> periods) {
    if (startMinute != null) return TimeRange(startMinute!, endMinute!);
    final slot = slotId == null ? null : periods[slotId];
    return slot;
  }

  MeetingRule copyWith({
    String? id,
    int? weekday,
    String? slotId,
    WeekPattern? weeks,
    String? teacherOverride,
    String? roomOverride,
    int? startMinute,
    int? endMinute,
    bool clearSlot = false,
    bool clearExplicitTime = false,
    bool clearTeacher = false,
    bool clearRoom = false,
  }) => MeetingRule(
    id: id ?? this.id,
    courseId: courseId,
    weekday: weekday ?? this.weekday,
    slotId: clearSlot ? null : (slotId ?? this.slotId),
    weeks: weeks ?? this.weeks,
    teacherOverride: clearTeacher
        ? null
        : (teacherOverride ?? this.teacherOverride),
    roomOverride: clearRoom ? null : (roomOverride ?? this.roomOverride),
    startMinute: clearExplicitTime ? null : (startMinute ?? this.startMinute),
    endMinute: clearExplicitTime ? null : (endMinute ?? this.endMinute),
  );
}

enum ChangeKind { cancel, replace }

class OccurrenceChange {
  OccurrenceChange._({
    required this.ruleId,
    required this.originalDate,
    required this.revision,
    required this.kind,
    this.actualDate,
    this.startMinute,
    this.endMinute,
    this.teacherOverride,
    this.roomOverride,
  }) {
    if (ruleId.trim().isEmpty || revision < 1) {
      throw ArgumentError('Change needs a rule ID and positive revision');
    }
    if ((startMinute == null) != (endMinute == null)) {
      throw ArgumentError('Start and end must be changed together');
    }
    if (startMinute != null) TimeRange(startMinute!, endMinute!);
  }

  factory OccurrenceChange.cancel({
    required String ruleId,
    required CalendarDate originalDate,
    required int revision,
  }) => OccurrenceChange._(
    ruleId: ruleId,
    originalDate: originalDate,
    revision: revision,
    kind: ChangeKind.cancel,
  );

  factory OccurrenceChange.replace({
    required String ruleId,
    required CalendarDate originalDate,
    required int revision,
    CalendarDate? actualDate,
    int? startMinute,
    int? endMinute,
    String? teacherOverride,
    String? roomOverride,
  }) => OccurrenceChange._(
    ruleId: ruleId,
    originalDate: originalDate,
    revision: revision,
    kind: ChangeKind.replace,
    actualDate: actualDate,
    startMinute: startMinute,
    endMinute: endMinute,
    teacherOverride: teacherOverride,
    roomOverride: roomOverride,
  );

  final String ruleId;
  final CalendarDate originalDate;
  final int revision;
  final ChangeKind kind;
  final CalendarDate? actualDate;
  final int? startMinute;
  final int? endMinute;
  final String? teacherOverride;
  final String? roomOverride;
  String get originId => '$ruleId@${originalDate.iso}';
}

class AddedOccurrence extends TimeRange {
  AddedOccurrence({
    required this.id,
    required this.courseId,
    required this.actualDate,
    required int startMinute,
    required int endMinute,
    this.teacherOverride,
    this.roomOverride,
  }) : super(startMinute, endMinute) {
    if (id.trim().isEmpty || id.contains('@') || courseId.trim().isEmpty) {
      throw ArgumentError('Independent occurrence needs unique IDs');
    }
  }

  final String id;
  final String courseId;
  final CalendarDate actualDate;
  final String? teacherOverride;
  final String? roomOverride;
}

class ScheduleSnapshot {
  ScheduleSnapshot({
    this.term,
    List<PeriodSlot> periods = const [],
    List<Course> courses = const [],
    List<MeetingRule> rules = const [],
    List<OccurrenceChange> changes = const [],
    List<AddedOccurrence> additions = const [],
    this.revision = 0,
  }) : periods = List.unmodifiable(periods),
       courses = List.unmodifiable(courses),
       rules = List.unmodifiable(rules),
       changes = List.unmodifiable(changes),
       additions = List.unmodifiable(additions);

  final TeachingTerm? term;
  final List<PeriodSlot> periods;
  final List<Course> courses;
  final List<MeetingRule> rules;
  final List<OccurrenceChange> changes;
  final List<AddedOccurrence> additions;
  final int revision;

  Map<String, OccurrenceChange> get effectiveChanges {
    final latest = <String, OccurrenceChange>{};
    for (final change in changes) {
      final previous = latest[change.originId];
      if (previous == null || change.revision > previous.revision) {
        latest[change.originId] = change;
      } else if (change.revision == previous.revision) {
        throw StateError('Duplicate change revision: ${change.originId}');
      }
    }
    return latest;
  }

  /// Structural validation. User-visible course conflicts are reported by
  /// the resolver, so an edit screen can show them before choosing to save.
  void validate() {
    if (revision < 0) throw ArgumentError.value(revision, 'revision');
    _checkUnique(periods.map((item) => item.id), 'period');
    _checkUnique(courses.map((item) => item.id), 'course');
    _checkUnique(rules.map((item) => item.id), 'rule');
    _checkUnique(additions.map((item) => item.id), 'added occurrence');
    final overlaps = findPeriodOverlaps(periods);
    if (overlaps.isNotEmpty) {
      throw StateError('Overlapping school periods: $overlaps');
    }
    final periodIds = periods.map((item) => item.id).toSet();
    final courseIds = courses.map((item) => item.id).toSet();
    final ruleById = {for (final rule in rules) rule.id: rule};
    for (final rule in rules) {
      final slotOk = rule.slotId == null || periodIds.contains(rule.slotId);
      if (term == null ||
          !slotOk ||
          !courseIds.contains(rule.courseId) ||
          rule.weeks.endWeek > term!.totalWeeks ||
          rule.weeks.weeksThrough(term!.totalWeeks).isEmpty) {
        throw StateError('Invalid course arrangement: ${rule.id}');
      }
    }
    for (final change in effectiveChanges.values) {
      final rule = ruleById[change.ruleId];
      final week = term?.weekOf(change.originalDate);
      if (rule == null ||
          week == null ||
          rule.weekday != change.originalDate.weekday ||
          !rule.weeks.contains(week)) {
        throw StateError(
          'Change has no original occurrence: ${change.originId}',
        );
      }
    }
    for (final added in additions) {
      if (!courseIds.contains(added.courseId)) {
        throw StateError('Added occurrence has no course: ${added.id}');
      }
    }
  }
}

void _checkUnique(Iterable<String> ids, String label) {
  final seen = <String>{};
  for (final id in ids) {
    if (!seen.add(id)) throw StateError('Duplicate $label ID: $id');
  }
}
