import 'models.dart';

class TimetableInfo {
  const TimetableInfo(this.id, this.name);
  final String id, name;
}

class TimetableState {
  const TimetableState(this.snapshot, this.timetables, this.activeId);
  final ScheduleSnapshot snapshot;
  final List<TimetableInfo> timetables;
  final String activeId;
}
