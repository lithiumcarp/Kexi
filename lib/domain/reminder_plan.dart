import '../local_preferences.dart';
import 'models.dart';
import 'occurrence_resolver.dart';

// UTC here is only calendar arithmetic. Native interprets serialized wall time
// in the current device timezone; no UTC instant is sent across the bridge.
DateTime _time(ResolvedOccurrence item, int minute) => DateTime.utc(
  item.actualDate.year,
  item.actualDate.month,
  item.actualDate.day,
).add(Duration(minutes: minute));
String _local(DateTime value) => value.toIso8601String().substring(0, 19);
String _clock(DateTime value) => _local(value).substring(11, 16);

class ReminderEvent {
  const ReminderEvent({
    required this.originId,
    required this.kind,
    required this.fire,
    required this.expires,
    required this.deadline,
    required this.title,
    required this.body,
  });
  final String originId, kind, title, body;
  final DateTime fire, expires, deadline;
  String get id => '$originId::$kind';
  Map<String, Object> toJson() => {
    'id': id,
    'originId': originId,
    'kind': kind,
    'fireLocal': _local(fire),
    'expiresLocal': _local(expires),
    'deadlineLocal': _local(deadline),
    'title': title,
    'body': body,
  };
}

class ReminderPlan {
  ReminderPlan._(
    this.revision,
    this.timetableId,
    this.preferences,
    this.events,
    this.liveCourses,
  );
  final int revision;
  final String timetableId;
  final LocalPreferences preferences;
  final List<ReminderEvent> events;
  final List<Map<String, Object>> liveCourses;
  factory ReminderPlan.fromSchedule(
    ScheduleSnapshot schedule,
    LocalPreferences preferences, {
    String timetableId = 'default',
  }) {
    final all = OccurrenceResolver(schedule).allOccurrences();
    final events = <ReminderEvent>[];
    for (var i = 0; i < all.length; i++) {
      final item = all[i];
      final originId = timetableId == 'default'
          ? item.originId
          : '$timetableId/${item.originId}';
      final start = _time(item, item.startMinute);
      final end = _time(item, item.endMinute);
      final place = item.room?.trim();
      final location = place == null || place.isEmpty ? '' : ' · $place';
      events.add(
        ReminderEvent(
          originId: originId,
          kind: 'before',
          fire: start.subtract(const Duration(minutes: 15)),
          // Keep the room visible while the student is still finding it;
          // the deadline still stops late delivery (R12 audit #7).
          expires: start.add(const Duration(minutes: 10)),
          deadline: start,
          title: '即将上课 · ${item.title}',
          body: '${_clock(start)}–${_clock(end)}$location',
        ),
      );
      final ending = end.subtract(const Duration(minutes: 5));
      events.add(
        ReminderEvent(
          originId: originId,
          kind: 'ending',
          fire: ending.isBefore(start) ? start : ending,
          expires: end,
          deadline: end,
          title: '即将下课 · ${item.title}',
          body: '${_clock(end)} 下课$location',
        ),
      );
      ResolvedOccurrence? next;
      // Search all resolved instances, including overlapping/moved courses.
      for (final candidate in all.skip(i + 1)) {
        final nextStart = _time(candidate, candidate.startMinute);
        if (nextStart.isBefore(end)) continue;
        if (nextStart.difference(end) > const Duration(days: 7)) break;
        next = candidate;
        break;
      }
      if (next != null) {
        final nextStart = _time(next, next.startMinute);
        final room = next.room?.trim();
        events.add(
          ReminderEvent(
            originId: originId,
            kind: 'after',
            fire: end,
            expires: end.add(const Duration(minutes: 2)),
            deadline: nextStart,
            title: '下一节 · ${next.title}',
            body:
                '${next.actualDate.month}月${next.actualDate.day}日 ${_clock(nextStart)}'
                '${room == null || room.isEmpty ? '' : ' · $room'}',
          ),
        );
      }
    }
    return ReminderPlan._(
      schedule.revision,
      timetableId,
      preferences,
      List.unmodifiable(events),
      List.unmodifiable([
        for (final item in all)
          <String, Object>{
            'originId': timetableId == 'default'
                ? item.originId
                : '$timetableId/${item.originId}',
            'startLocal': _local(_time(item, item.startMinute)),
            'endLocal': _local(_time(item, item.endMinute)),
            'title': item.title,
            'room': item.room ?? '',
            'teacher': item.teacher ?? '',
            'color': item.colorValue ?? 0xFF527FAE,
          },
      ]),
    );
  }
  Map<String, Object> toJson() => {
    'schema': 1,
    'revision': revision,
    'timetableId': timetableId,
    'enabled': preferences.remindersEnabled,
    'before': preferences.remindBefore,
    'ending': preferences.remindEnding,
    'after': preferences.remindAfter,
    'liveEnabled': preferences.liveActivities,
    'liveCourses': liveCourses,
    'events': events.map((e) => e.toJson()).toList(),
  };
}
