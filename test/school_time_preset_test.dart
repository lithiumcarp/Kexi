import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/importing/school_time_presets.dart';

void main() {
  test('public school reference is attributed and preserves every published interval', () {
    final preset = schoolTimePresets.single;
    expect(preset.scope, contains('2024'));
    expect(preset.source, startsWith('https://www.csu.edu.cn/'));
    final periods = preset.periods;
    expect(periods, hasLength(10));
    expect(periods.first.startMinute, parseClock('08:00'));
    expect(periods.last.endMinute, parseClock('20:40'));
    expect(findPeriodOverlaps(periods), isEmpty);
    expect(periods.map((p) => p.id).toSet(), hasLength(10));
  });
}
