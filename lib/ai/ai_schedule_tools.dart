Map<String, dynamic> _tool(
  String name,
  String description,
  Map<String, dynamic> properties,
  List<String> required,
) => {
  'type': 'function',
  'function': {
    'name': name,
    'description': description,
    'parameters': {
      'type': 'object',
      'properties': properties,
      'required': required,
      'additionalProperties': false,
    },
  },
};
const _string = {'type': 'string'};

List<Map<String, dynamic>> aiScheduleTools({required bool writable}) => [
  _tool(
    'query_schedule',
    '查询当前课表指定实际日期范围内课程，最多31天；origin/ref用于只改这一次。',
    {'first': _string, 'last': _string},
    ['first', 'last'],
  ),
  _tool(
    'describe_schedule',
    '只读当前课表的课程ID、上课安排ID、学校课时ID和有效教学周。修改前必须查询，不能猜测ID。',
    {},
    [],
  ),
  if (writable) ...[
    _tool(
      'propose_schedule_changes',
      '生成待执行的课表方案。最多8项；这不是保存，主机将决定确认或已授权自动执行。整条安排用rule_id；仅本次用查询到的origin。add_meeting/add_makeup用course_id或新课程course_name二选一。周期安排add_meeting/update_meeting用slot_id（学校作息）或start+end（大学自由时间）二选一；单次调整和补课可用start/end或slot_id。weeks必须为明确教学周列表。update_meeting的from_week表示只改从该周起的安排。修改已存在内容只填写变更字段；null表示恢复默认或清空可选字段。',
      {
        'operations': {
          'type': 'array',
          'minItems': 1,
          'maxItems': 8,
          'items': {
            'type': 'object',
            'additionalProperties': false,
            'properties': {
              'type': {
                'type': 'string',
                'enum': [
                  'add_meeting',
                  'update_course',
                  'update_meeting',
                  'remove_meeting',
                  'cancel_occurrence',
                  'reschedule_occurrence',
                  'add_makeup',
                ],
              },
              'course_id': _string,
              'course_name': _string,
              'rule_id': _string,
              'origin': _string,
              'name': _string,
              'short_name': {
                'type': ['string', 'null'],
              },
              'teacher': {
                'type': ['string', 'null'],
              },
              'room': {
                'type': ['string', 'null'],
              },
              'weekday': {'type': 'integer', 'minimum': 1, 'maximum': 7},
              'slot_id': _string,
              'weeks': {
                'type': 'array',
                'minItems': 1,
                'maxItems': 60,
                'items': {'type': 'integer', 'minimum': 1, 'maximum': 60},
              },
              'from_week': {'type': 'integer', 'minimum': 1, 'maximum': 60},
              'date': {'type': 'string', 'description': '实际日期 YYYY-MM-DD'},
              'start': {
                'type': 'string',
                'description': 'HH:mm，与end同时提供；或仅提供slot_id',
              },
              'end': _string,
            },
            'required': ['type'],
          },
        },
      },
      ['operations'],
    ),
    _tool(
      'prepare_schedule_undo',
      '为最近一次且之后无人工编辑的Agent修改生成撤销预览；尚未保存，必须由用户确认。',
      {},
      [],
    ),
  ],
];
