/// A date on the school calendar, without a timezone or time of day.
class CalendarDate implements Comparable<CalendarDate> {
  CalendarDate(this.year, this.month, this.day) {
    final normalized = DateTime.utc(year, month, day);
    if (normalized.year != year ||
        normalized.month != month ||
        normalized.day != day) {
      throw ArgumentError.value(iso, 'date', 'Invalid calendar date');
    }
  }

  factory CalendarDate.parse(String iso) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(iso)) {
      throw FormatException('Expected YYYY-MM-DD', iso);
    }
    return CalendarDate(
      int.parse(iso.substring(0, 4)),
      int.parse(iso.substring(5, 7)),
      int.parse(iso.substring(8, 10)),
    );
  }

  final int year;
  final int month;
  final int day;

  DateTime get _utc => DateTime.utc(year, month, day);
  int get weekday => _utc.weekday;
  String get iso =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  CalendarDate addDays(int count) {
    final shifted = _utc.add(Duration(days: count));
    return CalendarDate(shifted.year, shifted.month, shifted.day);
  }

  int daysSince(CalendarDate other) => _utc.difference(other._utc).inDays;

  @override
  int compareTo(CalendarDate other) => _utc.compareTo(other._utc);

  @override
  bool operator ==(Object other) =>
      other is CalendarDate &&
      year == other.year &&
      month == other.month &&
      day == other.day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => iso;
}

int parseClock(String clock) {
  if (!RegExp(r'^\d{2}:\d{2}$').hasMatch(clock)) {
    throw FormatException('Expected HH:mm', clock);
  }
  final hours = int.parse(clock.substring(0, 2));
  final minutes = int.parse(clock.substring(3, 5));
  if (hours > 24 || minutes > 59 || (hours == 24 && minutes != 0)) {
    throw FormatException('Invalid clock time', clock);
  }
  return hours * 60 + minutes;
}

String formatClock(int minuteOfDay) {
  if (minuteOfDay < 0 || minuteOfDay > 1440) {
    throw ArgumentError.value(minuteOfDay, 'minuteOfDay');
  }
  final hours = minuteOfDay ~/ 60;
  final minutes = minuteOfDay % 60;
  return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}';
}
