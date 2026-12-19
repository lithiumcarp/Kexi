import '../domain/calendar.dart';
import '../domain/models.dart';

class SchoolTimePreset {
  const SchoolTimePreset({
    required this.id,
    required this.school,
    required this.scope,
    required this.source,
    required this.times,
  });
  final String id, school, scope, source;
  final List<(String, String)> times;
  List<PeriodSlot> get periods => [
    for (var i = 0; i < times.length; i++)
      PeriodSlot(
        id: '$id-${i + 1}',
        label: '第 ${i + 1} 节',
        startMinute: parseClock(times[i].$1),
        endMinute: parseClock(times[i].$2),
        order: i,
        session: i < 4
            ? SchoolSession.morning
            : i < 8
            ? SchoolSession.afternoon
            : SchoolSession.eveningStudy,
      ),
  ];
}

/// Historical reference, never auto-selected or represented as the user's current school calendar.
const schoolTimePresets = [
  SchoolTimePreset(
    id: 'csu-2024-2025',
    school: '中南大学',
    scope: '学校公开的2024–2025学年第一学期作息；其他学期或校区需自行核对。',
    source: 'https://www.csu.edu.cn/__local/1/BF/B2/8E11649CEFE40A90E296F7CA808_3A565B63_15C0C.pdf',
    times: [
      ('08:00', '08:45'),
      ('08:55', '09:40'),
      ('10:00', '10:45'),
      ('10:55', '11:40'),
      ('14:00', '14:45'),
      ('14:55', '15:40'),
      ('16:00', '16:45'),
      ('16:55', '17:40'),
      ('19:00', '19:45'),
      ('19:55', '20:40'),
    ],
  ),
];
