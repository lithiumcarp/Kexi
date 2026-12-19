import '../domain/calendar.dart';
import '../domain/models.dart';
import '../domain/occurrence_resolver.dart';

/// Local calendar times are reinterpreted by Android after timezone changes.
class HomeWidgetCourse {
  HomeWidgetCourse(ResolvedOccurrence occurrence)
    : originId = occurrence.originId,
      courseId = occurrence.courseId,
      title = occurrence.title,
      room = occurrence.room ?? '',
      color = occurrence.colorValue ?? 0xFF527FAE,
      start = _time(occurrence, occurrence.startMinute),
      end = _time(occurrence, occurrence.endMinute);
  final String originId, courseId, title, room;
  final int color;
  final DateTime start, end;
  static DateTime _time(ResolvedOccurrence item, int minute) => DateTime(
    item.actualDate.year,
    item.actualDate.month,
    item.actualDate.day,
    minute ~/ 60,
    minute % 60,
  );
  Map<String, Object> toJson() => {
    'originId': originId,
    'courseId': courseId,
    'title': _short(title, 160),
    'room': _short(room, 120),
    'color': color,
    'startLocal': wallTime(start),
    'endLocal': wallTime(end),
  };
}

String wallTime(DateTime time) => time.toIso8601String().substring(0, 19);
String _short(String text, int limit) =>
    text.length <= limit ? text : text.substring(0, limit);

class HomeWidgetSelection {
  const HomeWidgetSelection(this.current, this.next);
  final HomeWidgetCourse? current, next;
}

/// R13: how far ahead the widget looks for the next class (was 36 hours,
/// which left Friday evening blank until Sunday morning).
const homeWidgetHorizon = Duration(days: 7);

class HomeWidgetTable {
  HomeWidgetTable._(
    this.id,
    this.name,
    this.revision,
    this.validFrom,
    this.validUntil,
    this.courses,
    this.firstMonday,
    this.totalWeeks,
  );
  final String id, name;
  final int revision;
  final DateTime validFrom, validUntil;
  final List<HomeWidgetCourse> courses;
  final CalendarDate? firstMonday;
  final int totalWeeks;

  factory HomeWidgetTable.resolve({
    required String id,
    required String name,
    required ScheduleSnapshot schedule,
    required DateTime now,
    int maxCourses = 768,
  }) {
    if (maxCourses < 1) throw ArgumentError.value(maxCourses, 'maxCourses');
    final today = CalendarDate(now.year, now.month, now.day);
    final last = today.addDays(120);
    final resolved = OccurrenceResolver(schedule)
        .between(today, last)
        .map(HomeWidgetCourse.new)
        .where((item) => item.end.isAfter(now))
        .toList();
    var until = DateTime(last.year, last.month, last.day);
    if (resolved.length > maxCourses &&
        resolved[maxCourses].start.isBefore(until)) {
      until = resolved[maxCourses].start;
    }
    return HomeWidgetTable._(
      id,
      _short(name, 80),
      schedule.revision,
      now,
      until,
      List.unmodifiable(resolved.take(maxCourses)),
      schedule.term?.firstMonday,
      schedule.term?.totalWeeks ?? 0,
    );
  }

  HomeWidgetSelection at(DateTime now) {
    HomeWidgetCourse? current, next;
    for (final item in courses) {
      if (!item.start.isAfter(now) && item.end.isAfter(now)) {
        current ??= item;
      } else if (item.start.isAfter(now) &&
          item.start.difference(now) <= homeWidgetHorizon) {
        next ??= item;
      }
    }
    return HomeWidgetSelection(current, next);
  }

  bool validAt(DateTime now) =>
      !now.isBefore(validFrom) && now.isBefore(validUntil);

  static HomeWidgetTable? bound(
    List<HomeWidgetTable> tables, {
    required String activeId,
    String? fixedId,
  }) {
    for (final table in tables) {
      if (table.id == (fixedId ?? activeId)) return table;
    }
    return null;
  }

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'revision': revision,
    'validFromLocal': wallTime(validFrom),
    'validUntilLocal': wallTime(validUntil),
    if (firstMonday case final date?)
      'termFirstMondayLocal': wallTime(
        DateTime(date.year, date.month, date.day),
      ),
    'termTotalWeeks': totalWeeks,
    'courses': courses.map((course) => course.toJson()).toList(),
  };
}
