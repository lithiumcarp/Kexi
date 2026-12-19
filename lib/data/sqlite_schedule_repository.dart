import 'dart:convert';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../domain/calendar.dart';
import '../domain/csv_backup.dart';
import '../domain/models.dart';
import '../domain/occurrence_resolver.dart';
import '../domain/period_naming.dart';
import '../domain/timetable.dart';
import '../local_preferences.dart';
import 'schema_v6_migration.dart';

class StaleScheduleRevision implements Exception {
  const StaleScheduleRevision(this.expected, this.actual);
  final int expected;
  final int actual;

  @override
  String toString() =>
      'Schedule was changed since revision $expected (current: $actual)';
}

/// The six active schedule tables also remain readable by native reminders.
class SqliteScheduleRepository {
  SqliteScheduleRepository._(this._database, this._factory);

  static const schemaVersion = SchemaV6Migration.version;
  static const databaseName = 'ruqiclass.db';
  final Database _database;
  final DatabaseFactory _factory;
  Future<Database>? _preferencesOpening;

  static Future<SqliteScheduleRepository> open({
    String? path,
    DatabaseFactory? factory,
  }) async {
    final selectedFactory = factory ?? databaseFactory;
    final selectedPath =
        path ??
        pathJoin(await selectedFactory.getDatabasesPath(), databaseName);
    // Copy the original file before any schema upgrade; never auto-deleted.
    if (selectedPath != inMemoryDatabasePath) {
      try {
        SchemaV6Migration.prepare(selectedPath);
      } on Object catch (error) {
        throw StateError('升级前备份课表数据库失败，已停止升级以保护原数据：$error');
      }
    }
    var deferForeignKeys = false;
    final db = await selectedFactory.openDatabase(
      selectedPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async {
          final current = Sqflite.firstIntValue(
            await db.rawQuery('PRAGMA user_version'),
          );
          // The v6 table rebuild must run with foreign keys off (SQLite cannot
          // toggle them inside the opening transaction); enabled right after.
          deferForeignKeys = (current ?? 0) < schemaVersion;
          if (!deferForeignKeys) await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await _createV1(db, 1);
          await _upgrade(db, 1, version);
        },
        onUpgrade: _upgrade,
        onDowngrade: (db, oldVersion, newVersion) async {
          throw StateError(
            'Database schema $oldVersion is newer than supported $newVersion',
          );
        },
      ),
    );
    if (deferForeignKeys) await db.execute('PRAGMA foreign_keys = ON');
    SchemaV6Migration.pendingFromVersion = null;
    SchemaV6Migration.pendingBackup = null;
    return SqliteScheduleRepository._(db, selectedFactory);
  }

  /// Latest schema audit row (null for databases created before tracking).
  Future<Map<String, Object?>?> lastMigration() async {
    final rows = await _database.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='schema_migrations'",
    );
    if (rows.isEmpty) return null;
    final audit = await _database.query(
      'schema_migrations',
      orderBy: 'to_version DESC',
      limit: 1,
    );
    return audit.isEmpty ? null : audit.single;
  }

  static String pathJoin(String parent, String name) => path.join(parent, name);

  static Future<void> _upgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2 && newVersion >= 2) {
      // Sqflite runs creation/upgrades in its opening transaction. Existing
      // identities, times, order and course references remain unchanged.
      await db.execute('ALTER TABLE period_slots ADD COLUMN session TEXT');
    }
    if (oldVersion < 3 && newVersion >= 3) {
      await db.execute('''
        CREATE TABLE timetables (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          payload TEXT NOT NULL,
          created_order INTEGER NOT NULL UNIQUE
        )
      ''');
      await db.execute('''
        CREATE TABLE active_timetable (
          singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
          timetable_id TEXT NOT NULL REFERENCES timetables(id)
        )
      ''');
      await db.insert('timetables', {
        'id': 'default',
        'name': '我的课表',
        'payload': await _encodeRows(db),
        'created_order': 0,
      });
      await db.insert('active_timetable', {
        'singleton': 1,
        'timetable_id': 'default',
      });
    }
    if (oldVersion < 4 && newVersion >= 4) {
      await db.execute('''
        CREATE TABLE ai_schedule_actions (
          id TEXT PRIMARY KEY,
          timetable_id TEXT NOT NULL REFERENCES timetables(id) ON DELETE CASCADE,
          request TEXT NOT NULL,
          before_csv TEXT NOT NULL,
          items TEXT NOT NULL,
          after_revision INTEGER NOT NULL,
          created_ms INTEGER NOT NULL,
          undo_id TEXT,
          undone_revision INTEGER
        )
      ''');
      await db.execute(
        'CREATE INDEX ai_actions_timetable ON ai_schedule_actions(timetable_id, after_revision)',
      );
    }
    if (oldVersion < 5 && newVersion >= 5) {
      await db.execute('''
        CREATE TABLE import_batches (
          id TEXT PRIMARY KEY,
          timetable_id TEXT NOT NULL REFERENCES timetables(id) ON DELETE CASCADE,
          origin_timetable_id TEXT NOT NULL,
          filename TEXT NOT NULL,
          before_payload TEXT NOT NULL,
          after_payload TEXT NOT NULL,
          provenance TEXT NOT NULL,
          created_ms INTEGER NOT NULL,
          after_revision INTEGER NOT NULL,
          undone INTEGER NOT NULL DEFAULT 0 CHECK (undone IN (0, 1)),
          undone_revision INTEGER
        )
      ''');
      await db.execute(
        'CREATE INDEX import_batches_timetable ON import_batches(timetable_id, after_revision)',
      );
      for (final table in ['import_drafts', 'import_recipes']) {
        await db.execute('''
          CREATE TABLE $table (
            id TEXT PRIMARY KEY,
            value TEXT NOT NULL,
            updated_ms INTEGER NOT NULL
          )
        ''');
      }
    }
    if (oldVersion < 6 && newVersion >= 6) {
      await SchemaV6Migration.apply(db);
    }
  }

  static Future<void> _createV1(Database db, int version) async {
    await db.execute('''
      CREATE TABLE metadata (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        revision INTEGER NOT NULL CHECK (revision >= 0)
      )
    ''');
    await db.insert('metadata', {'id': 1, 'revision': 0});
    await db.execute('''
      CREATE TABLE terms (
        singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
        id TEXT NOT NULL UNIQUE,
        first_monday TEXT NOT NULL,
        total_weeks INTEGER NOT NULL CHECK (total_weeks > 0)
      )
    ''');
    await db.execute('''
      CREATE TABLE period_slots (
        id TEXT PRIMARY KEY,
        label TEXT NOT NULL,
        start_minute INTEGER NOT NULL,
        end_minute INTEGER NOT NULL,
        display_order INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE courses (
        id TEXT PRIMARY KEY,
        full_name TEXT NOT NULL,
        short_name TEXT,
        teacher TEXT,
        room TEXT,
        color_value INTEGER
      )
    ''');
    await db.execute('''
      CREATE TABLE meeting_rules (
        id TEXT PRIMARY KEY,
        course_id TEXT NOT NULL REFERENCES courses(id),
        weekday INTEGER NOT NULL CHECK (weekday BETWEEN 1 AND 7),
        slot_id TEXT NOT NULL REFERENCES period_slots(id),
        week_kind TEXT NOT NULL,
        week_start INTEGER NOT NULL,
        week_end INTEGER NOT NULL,
        custom_weeks_json TEXT NOT NULL,
        teacher_override TEXT,
        room_override TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE occurrence_changes (
        origin_id TEXT PRIMARY KEY,
        rule_id TEXT NOT NULL REFERENCES meeting_rules(id),
        original_date TEXT NOT NULL,
        change_revision INTEGER NOT NULL,
        kind TEXT NOT NULL,
        actual_date TEXT,
        start_minute INTEGER,
        end_minute INTEGER,
        teacher_override TEXT,
        room_override TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE added_occurrences (
        id TEXT PRIMARY KEY,
        course_id TEXT NOT NULL REFERENCES courses(id),
        actual_date TEXT NOT NULL,
        start_minute INTEGER NOT NULL,
        end_minute INTEGER NOT NULL,
        teacher_override TEXT,
        room_override TEXT
      )
    ''');
  }

  Future<ScheduleSnapshot> load() =>
      _database.transaction((txn) => _readSnapshot(txn));

  Future<TimetableState> loadState() =>
      _database.transaction((txn) => _readState(txn));

  /// Reads another timetable for reuse without activating or archiving it.
  Future<ScheduleSnapshot> readTimetable(String id) =>
      _database.transaction((txn) async {
        final current = await _readSnapshot(txn);
        if (id == await _activeId(txn)) return current;
        final rows = await txn.query(
          'timetables',
          where: 'id = ?',
          whereArgs: [id],
        );
        if (rows.length != 1) throw StateError('Timetable does not exist: $id');
        return _snapshotFromRows(
          _decodePayload(rows.single['payload'] as String),
          current.revision,
        );
      });

  static Future<ScheduleSnapshot> _readSnapshot(DatabaseExecutor txn) async {
    final metadata = await txn.query('metadata', where: 'id = 1');
    if (metadata.length != 1) {
      throw StateError('Schedule metadata is missing; original database kept');
    }
    final termRows = await txn.query('terms');
    final periodRows = await txn.query(
      'period_slots',
      orderBy: 'display_order',
    );
    final courseRows = await txn.query('courses', orderBy: 'id');
    final ruleRows = await txn.query('meeting_rules', orderBy: 'id');
    final changeRows = await txn.query(
      'occurrence_changes',
      orderBy: 'origin_id',
    );
    final addedRows = await txn.query('added_occurrences', orderBy: 'id');

    return _snapshotFromRows({
      'terms': termRows,
      'period_slots': periodRows,
      'courses': courseRows,
      'meeting_rules': ruleRows,
      'occurrence_changes': changeRows,
      'added_occurrences': addedRows,
    }, metadata.single['revision'] as int);
  }

  static ScheduleSnapshot _snapshotFromRows(
    Map<String, List<Map<String, Object?>>> tables,
    int revision,
  ) {
    final termRows = tables['terms']!;
    final snapshot = ScheduleSnapshot(
      revision: revision,
      term: termRows.isEmpty
          ? null
          : TeachingTerm(
              id: termRows.single['id'] as String,
              firstMonday: CalendarDate.parse(
                termRows.single['first_monday'] as String,
              ),
              totalWeeks: termRows.single['total_weeks'] as int,
            ),
      periods: canonicalPeriods([
        for (final row in tables['period_slots']!)
          PeriodSlot(
            id: row['id'] as String,
            label: row['label'] as String,
            startMinute: row['start_minute'] as int,
            endMinute: row['end_minute'] as int,
            order: row['display_order'] as int,
            session: row['session'] == null
                ? null
                : SchoolSession.values.byName(row['session'] as String),
          ),
      ]),
      courses: [
        for (final row in tables['courses']!)
          Course(
            id: row['id'] as String,
            fullName: row['full_name'] as String,
            shortName: row['short_name'] as String?,
            teacher: row['teacher'] as String?,
            room: row['room'] as String?,
            colorValue: row['color_value'] as int?,
            iconKey: row['icon_key'] as String?,
          ),
      ],
      rules: [
        for (final row in tables['meeting_rules']!)
          MeetingRule(
            id: row['id'] as String,
            courseId: row['course_id'] as String,
            weekday: row['weekday'] as int,
            slotId: row['slot_id'] as String?,
            weeks: _weekPatternFromRow(row),
            teacherOverride: row['teacher_override'] as String?,
            roomOverride: row['room_override'] as String?,
            startMinute: row['start_minute'] as int?,
            endMinute: row['end_minute'] as int?,
          ),
      ],
      changes: [
        for (final row in tables['occurrence_changes']!) _changeFromRow(row),
      ],
      additions: [
        for (final row in tables['added_occurrences']!)
          AddedOccurrence(
            id: row['id'] as String,
            courseId: row['course_id'] as String,
            actualDate: CalendarDate.parse(row['actual_date'] as String),
            startMinute: row['start_minute'] as int,
            endMinute: row['end_minute'] as int,
            teacherOverride: row['teacher_override'] as String?,
            roomOverride: row['room_override'] as String?,
          ),
      ],
    );
    snapshot.validate();
    return snapshot;
  }

  /// Replaces one coherent schedule in a transaction. If any statement fails,
  /// the previous schedule and revision remain intact.
  Future<int> save(ScheduleSnapshot snapshot) async {
    snapshot.validate();
    return _database.transaction((txn) async {
      final rows = await txn.query('metadata', where: 'id = 1');
      if (rows.length != 1) {
        throw StateError('Schedule metadata is missing; refusing to write');
      }
      final currentRevision = rows.single['revision'] as int;
      if (snapshot.revision != currentRevision) {
        throw StaleScheduleRevision(snapshot.revision, currentRevision);
      }

      await _replaceSnapshot(txn, snapshot);
      await _archiveActive(txn);
      return _incrementRevision(txn);
    });
  }

  /// The target guard, schedule, catalog and undo evidence share one transaction.
  Future<TimetableState> commitImport({
    required String id,
    required String targetId,
    required int expectedRevision,
    required ScheduleSnapshot draft,
    required String filename,
    String? newTimetableName,
    Map<String, dynamic> provenance = const {},
  }) async {
    if (id.trim().isEmpty) throw ArgumentError.value(id, 'id');
    draft.validate();
    final encodedProvenance = jsonEncode(provenance);
    return _database.transaction((txn) async {
      if (await _activeId(txn) != targetId) {
        throw StateError('课表已切换，请重新核对导入目标。');
      }
      final current = await _readSnapshot(txn);
      if (current.revision != expectedRevision) {
        throw StaleScheduleRevision(expectedRevision, current.revision);
      }
      if (draft.revision != expectedRevision) {
        throw StaleScheduleRevision(draft.revision, current.revision);
      }
      final duplicate = await txn.query(
        'import_batches',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (duplicate.isNotEmpty) {
        throw StateError('该导入批次已经保存，请重新读取导入结果。');
      }
      var timetableId = targetId;
      var before = await _encodeRows(txn);
      if (newTimetableName != null) {
        final catalog = await _catalog(txn);
        final name = _checkedName(newTimetableName, catalog);
        timetableId = 'import-$id';
        if (catalog.any((row) => row['id'] == timetableId)) {
          throw StateError('导入课表标识已存在，请重新开始导入。');
        }
        before = jsonEncode({
          'schemaVersion': 1,
          'tables': {for (final table in _scheduleTables) table: []},
        });
        await _archiveActive(txn);
        await txn.insert('timetables', {
          'id': timetableId,
          'name': name,
          'payload': before,
          'created_order': catalog.isEmpty
              ? 0
              : (catalog.last['created_order'] as int) + 1,
        });
        await txn.update('active_timetable', {
          'timetable_id': timetableId,
        }, where: 'singleton = 1');
      }
      await _replaceSnapshot(txn, draft);
      await _archiveActive(txn);
      final nextRevision = await _incrementRevision(txn);
      await txn.insert('import_batches', {
        'id': id,
        'timetable_id': timetableId,
        'origin_timetable_id': targetId,
        'filename': filename,
        'before_payload': before,
        'after_payload': await _encodeRows(txn),
        'provenance': encodedProvenance,
        'created_ms': DateTime.now().millisecondsSinceEpoch,
        'after_revision': nextRevision,
      });
      return _readState(txn);
    });
  }

  Future<List<Map<String, Object?>>> loadImportHistory(String timetableId) =>
      _database.query(
        'import_batches',
        where: 'timetable_id = ?',
        whereArgs: [timetableId],
        orderBy: 'after_revision DESC',
      );

  Future<Map<String, dynamic>> previewImportUndo(String id) =>
      _database.transaction((txn) async {
        final plan = await _planImportUndo(txn, id);
        return {
          'canUndo': plan.conflicts.isEmpty,
          'conflicts': plan.conflicts,
          'summary': plan.summary,
        };
      });

  Future<TimetableState> undoImport(
    String id, {
    required int expectedRevision,
  }) => _database.transaction((txn) async {
    final current = await _readSnapshot(txn);
    if (current.revision != expectedRevision) {
      throw StaleScheduleRevision(expectedRevision, current.revision);
    }
    final plan = await _planImportUndo(txn, id);
    if (plan.conflicts.isNotEmpty || plan.draft == null) {
      throw StateError(plan.conflicts.join('\n'));
    }
    await _replaceSnapshot(txn, plan.draft!);
    await _archiveActive(txn);
    final next = await _incrementRevision(txn);
    await txn.update(
      'import_batches',
      {'undone': 1, 'undone_revision': next},
      where: 'id = ? AND undone = 0',
      whereArgs: [id],
    );
    return _readState(txn);
  });

  static Future<
    ({ScheduleSnapshot? draft, List<String> conflicts, String summary})
  >
  _planImportUndo(DatabaseExecutor txn, String id) async {
    final records = await txn.query(
      'import_batches',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (records.isEmpty) {
      return (draft: null, conflicts: ['找不到该导入批次。'], summary: '无法撤销');
    }
    final record = records.single;
    if (record['undone'] != 0 || record['undone_revision'] != null) {
      return (draft: null, conflicts: ['该导入批次已经撤销。'], summary: '已经撤销');
    }
    if (record['timetable_id'] != await _activeId(txn)) {
      return (draft: null, conflicts: ['请先切换到该导入批次所属的课表。'], summary: '需要切换课表');
    }
    final currentSnapshot = await _readSnapshot(txn);
    final before = _decodePayload(record['before_payload'] as String);
    final after = _decodePayload(record['after_payload'] as String);
    final current = _decodePayload(await _encodeRows(txn));
    final conflicts = <String>[];
    final merged = <String, List<Map<String, Object?>>>{};
    var affected = 0;
    for (final table in _scheduleTables) {
      final key = table == 'terms'
          ? 'singleton'
          : table == 'occurrence_changes'
          ? 'origin_id'
          : 'id';
      final oldRows = {for (final row in before[table]!) row[key]: row};
      final importedRows = {for (final row in after[table]!) row[key]: row};
      final actualRows = {for (final row in current[table]!) row[key]: row};
      final resultRows = Map<Object?, Map<String, Object?>>.of(actualRows);
      for (final rowId in {...oldRows.keys, ...importedRows.keys}) {
        final oldRow = oldRows[rowId];
        final importedRow = importedRows[rowId];
        if (_sameRow(oldRow, importedRow)) continue;
        affected++;
        if (!_sameRow(actualRows[rowId], importedRow)) {
          final name =
              actualRows[rowId]?['full_name'] ??
              importedRow?['full_name'] ??
              rowId;
          conflicts.add('$name（$table）在导入后已有修改，请先核对。');
          continue;
        }
        if (oldRow == null) {
          resultRows.remove(rowId);
        } else {
          resultRows[rowId] = oldRow;
        }
      }
      merged[table] = resultRows.values.toList();
    }
    ScheduleSnapshot? draft;
    if (conflicts.isEmpty) {
      try {
        draft = _snapshotFromRows(merged, currentSnapshot.revision);
        final previousConflicts = _conflictIdentities(currentSnapshot);
        if (_conflictIdentities(draft)
            .difference(previousConflicts)
            .isNotEmpty) {
          conflicts.add('撤销后会与后续课程产生新的时间冲突，请先核对。');
        }
      } catch (_) {
        conflicts.add('后续安排仍依赖该批次的课程、作息或校历，请先核对后再撤销。');
      }
    }
    return (
      draft: draft,
      conflicts: conflicts,
      summary: '撤销 ${record['filename']} 的 $affected 项数据变更',
    );
  }

  static bool _sameRow(Map<String, Object?>? a, Map<String, Object?>? b) =>
      a == null || b == null
      ? a == b
      : a.length == b.length &&
            a.entries.every(
              (entry) =>
                  b.containsKey(entry.key) && b[entry.key] == entry.value,
            );

  static Set<String> _conflictIdentities(ScheduleSnapshot snapshot) => {
    for (final conflict in OccurrenceResolver(snapshot).conflictSamples())
      jsonEncode([
        for (final item in [conflict.first, conflict.second])
          [
            item.originId,
            item.actualDate.iso,
            item.startMinute,
            item.endMinute,
          ],
      ]),
  };

  Future<void> _saveImportSupport(
    String table,
    String id,
    Map<String, dynamic> value,
  ) async {
    if (id.trim().isEmpty) throw ArgumentError.value(id, 'id');
    await _database.insert(table, {
      'id': id,
      'value': jsonEncode(value),
      'updated_ms': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> saveImportDraft(String id, Map<String, dynamic> value) =>
      _saveImportSupport('import_drafts', id, value);

  Future<List<Map<String, dynamic>>> loadImportDrafts() async => [
    for (final row in await _database.query(
      'import_drafts',
      orderBy: 'updated_ms DESC, id',
    ))
      {
        ...jsonDecode(row['value'] as String) as Map<String, dynamic>,
        'id': row['id'],
        'updatedMs': row['updated_ms'],
      },
  ];

  Future<void> deleteImportDraft(String id) async {
    await _database.delete('import_drafts', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> saveImportRecipe(String id, Map<String, dynamic> value) =>
      _saveImportSupport('import_recipes', id, value);

  Future<Map<String, Map<String, dynamic>>> loadImportRecipes() async => {
    for (final row in await _database.query('import_recipes', orderBy: 'id'))
      row['id'] as String:
          jsonDecode(row['value'] as String) as Map<String, dynamic>,
  };

  Future<void> clearImportSupport({bool history = false}) =>
      _database.transaction((txn) async {
        await txn.delete('import_drafts');
        await txn.delete('import_recipes');
        if (history) await txn.delete('import_batches');
      });

  Future<int> importSupportBytes() => _database.transaction((txn) async {
    var bytes = 0;
    for (final table in ['import_drafts', 'import_recipes', 'import_batches']) {
      final columns = table == 'import_batches'
          ? ['before_payload', 'after_payload', 'provenance', 'filename']
          : ['value'];
      final expression = columns
          .map((column) => 'length(CAST($column AS BLOB))')
          .join(' + ');
      final rows = await txn.rawQuery(
        'SELECT COALESCE(SUM($expression), 0) AS bytes FROM $table',
      );
      bytes += rows.single['bytes'] as int;
    }
    return bytes;
  });

  Future<Map<String, Object?>?> agentRecord(String id) async {
    final rows = await _database.query(
      'ai_schedule_actions',
      where: 'id=?',
      whereArgs: [id],
    );
    return rows.firstOrNull;
  }

  /// Audit summaries only; snapshots never leave this repository via history.
  Future<List<Map<String, Object?>>> agentHistory(String timetableId) =>
      _database.query(
        'ai_schedule_actions',
        columns: [
          'id',
          'timetable_id',
          'items',
          'after_revision',
          'created_ms',
          'undo_id',
          'undone_revision',
        ],
        where: 'timetable_id=?',
        whereArgs: [timetableId],
        orderBy: 'after_revision DESC',
        limit: 50,
      );

  Future<ScheduleSnapshot> agentUndoDraft(
    String id,
    String timetableId,
    int revision,
  ) => _database.transaction((txn) async {
    if (await _activeId(txn) != timetableId) throw StateError('课表已切换，请重新生成方案。');
    final current = await _readSnapshot(txn);
    final rows = await txn.query(
      'ai_schedule_actions',
      where: 'id=? AND timetable_id=?',
      whereArgs: [id, timetableId],
    );
    if (rows.isEmpty ||
        rows.single['undo_id'] != null ||
        rows.single['undone_revision'] != null ||
        rows.single['after_revision'] != current.revision ||
        revision != current.revision) {
      throw StateError('这项操作之后已有编辑或已经撤销，不能覆盖后续修改。');
    }
    final original = CsvBackup.decode(rows.single['before_csv'] as String);
    return ScheduleSnapshot(
      term: original.term,
      periods: original.periods,
      courses: original.courses,
      rules: original.rules,
      changes: original.changes,
      additions: original.additions,
      revision: current.revision,
    );
  });

  /// Timetable, optimistic revision, idempotency, history and undo are one commit.
  Future<int> saveAgent(
    ScheduleSnapshot draft, {
    required String timetableId,
    required String actionId,
    required String request,
    required List<Map<String, dynamic>> items,
    String? undoId,
    void Function()? beforeWrite,
  }) async {
    draft.validate();
    if (OccurrenceResolver(draft).findConflicts().isNotEmpty) {
      throw StateError('课程时间冲突，未修改课表。');
    }
    return _database.transaction((txn) async {
      if (await _activeId(txn) != timetableId) {
        throw StateError('课表已切换，请重新生成方案。');
      }
      final duplicate = await txn.query(
        'ai_schedule_actions',
        where: 'id=?',
        whereArgs: [actionId],
      );
      if (duplicate.isNotEmpty) {
        final row = duplicate.single;
        if (row['timetable_id'] != timetableId || row['request'] != request) {
          throw StateError('操作标识不匹配，已阻止重复请求。');
        }
        return row['after_revision'] as int;
      }
      final current = await _readSnapshot(txn);
      if (current.revision != draft.revision) {
        throw StaleScheduleRevision(draft.revision, current.revision);
      }
      if (undoId != null) {
        final rows = await txn.query(
          'ai_schedule_actions',
          where: 'id=? AND timetable_id=?',
          whereArgs: [undoId, timetableId],
        );
        if (rows.isEmpty ||
            rows.single['undo_id'] != null ||
            rows.single['undone_revision'] != null ||
            rows.single['after_revision'] != current.revision) {
          throw StateError('撤销条件已变化，请重新查看。');
        }
        // The caller cannot replace an undo with an arbitrary snapshot.
        final before = CsvBackup.decode(rows.single['before_csv'] as String);
        final rebased = ScheduleSnapshot(
          term: before.term,
          periods: before.periods,
          courses: before.courses,
          rules: before.rules,
          changes: before.changes,
          additions: before.additions,
          revision: current.revision,
        );
        if (CsvBackup.encode(rebased) != CsvBackup.encode(draft)) {
          throw StateError('撤销内容与原始记录不匹配。');
        }
      }
      final backup = CsvBackup.encode(current);
      beforeWrite?.call();
      await _replaceSnapshot(txn, draft);
      await _archiveActive(txn);
      final next = await _incrementRevision(txn);
      await txn.insert('ai_schedule_actions', {
        'id': actionId,
        'timetable_id': timetableId,
        'request': request,
        'before_csv': backup,
        'items': jsonEncode(items),
        'after_revision': next,
        'created_ms': DateTime.now().millisecondsSinceEpoch,
        'undo_id': undoId,
      });
      if (undoId != null) {
        await txn.update(
          'ai_schedule_actions',
          {'undone_revision': next},
          where: 'id=?',
          whereArgs: [undoId],
        );
      }
      // Bounded local history; only the latest unchanged operation is undoable.
      await txn.rawDelete(
        'DELETE FROM ai_schedule_actions WHERE timetable_id=? AND id NOT IN (SELECT id FROM ai_schedule_actions WHERE timetable_id=? ORDER BY after_revision DESC LIMIT 50)',
        [timetableId, timetableId],
      );
      beforeWrite?.call();
      return next;
    });
  }

  static Future<void> _clearRows(DatabaseExecutor txn) async {
    for (final table in [
      'occurrence_changes',
      'added_occurrences',
      'meeting_rules',
      'courses',
      'period_slots',
      'terms',
    ]) {
      await txn.delete(table);
    }
  }

  static Future<void> _replaceSnapshot(
    DatabaseExecutor txn,
    ScheduleSnapshot snapshot,
  ) async {
    await _clearRows(txn);

    final term = snapshot.term;
    if (term != null) {
      await txn.insert('terms', {
        'singleton': 1,
        'id': term.id,
        'first_monday': term.firstMonday.iso,
        'total_weeks': term.totalWeeks,
      });
    }
    for (final slot in snapshot.periods) {
      await txn.insert('period_slots', {
        'id': slot.id,
        'label': slot.label,
        'start_minute': slot.startMinute,
        'end_minute': slot.endMinute,
        'display_order': slot.order,
        'session': slot.session?.name,
      });
    }
    for (final course in snapshot.courses) {
      await txn.insert('courses', {
        'id': course.id,
        'full_name': course.fullName,
        'short_name': course.shortName,
        'teacher': course.teacher,
        'room': course.room,
        'color_value': course.colorValue,
        'icon_key': course.iconKey,
      });
    }
    for (final rule in snapshot.rules) {
      await txn.insert('meeting_rules', {
        'id': rule.id,
        'course_id': rule.courseId,
        'weekday': rule.weekday,
        'slot_id': rule.slotId,
        'week_kind': rule.weeks.kind.name,
        'week_start': rule.weeks.startWeek,
        'week_end': rule.weeks.endWeek,
        'custom_weeks_json': jsonEncode(rule.weeks.customWeeks),
        'teacher_override': rule.teacherOverride,
        'room_override': rule.roomOverride,
        'start_minute': rule.startMinute,
        'end_minute': rule.endMinute,
      });
    }
    for (final change in snapshot.effectiveChanges.values) {
      await txn.insert('occurrence_changes', {
        'origin_id': change.originId,
        'rule_id': change.ruleId,
        'original_date': change.originalDate.iso,
        'change_revision': change.revision,
        'kind': change.kind.name,
        'actual_date': change.actualDate?.iso,
        'start_minute': change.startMinute,
        'end_minute': change.endMinute,
        'teacher_override': change.teacherOverride,
        'room_override': change.roomOverride,
      });
    }
    for (final added in snapshot.additions) {
      await txn.insert('added_occurrences', {
        'id': added.id,
        'course_id': added.courseId,
        'actual_date': added.actualDate.iso,
        'start_minute': added.startMinute,
        'end_minute': added.endMinute,
        'teacher_override': added.teacherOverride,
        'room_override': added.roomOverride,
      });
    }
  }

  static const _scheduleTables = [
    'terms',
    'period_slots',
    'courses',
    'meeting_rules',
    'occurrence_changes',
    'added_occurrences',
  ];

  static Future<String> _encodeRows(DatabaseExecutor txn) async => jsonEncode({
    'schemaVersion': 1,
    'tables': {
      for (final table in _scheduleTables) table: await txn.query(table),
    },
  });

  static Future<String> _activeId(DatabaseExecutor txn) async {
    final rows = await txn.query('active_timetable', where: 'singleton = 1');
    if (rows.length != 1) throw StateError('Active timetable is missing');
    return rows.single['timetable_id'] as String;
  }

  static Future<List<Map<String, Object?>>> _catalog(DatabaseExecutor txn) =>
      txn.query('timetables', orderBy: 'created_order');

  static Future<TimetableState> _readState(DatabaseExecutor txn) async {
    final activeId = await _activeId(txn);
    final rows = await _catalog(txn);
    if (!rows.any((row) => row['id'] == activeId)) {
      throw StateError('Active timetable has no catalog entry');
    }
    return TimetableState(
      await _readSnapshot(txn),
      List.unmodifiable([
        for (final row in rows)
          TimetableInfo(row['id'] as String, row['name'] as String),
      ]),
      activeId,
    );
  }

  static Future<void> _archiveActive(DatabaseExecutor txn) async {
    final id = await _activeId(txn);
    final changed = await txn.update(
      'timetables',
      {'payload': await _encodeRows(txn)},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed != 1) throw StateError('Active timetable archive is missing');
  }

  static Future<int> _incrementRevision(DatabaseExecutor txn) async {
    final rows = await txn.query('metadata', where: 'id = 1');
    if (rows.length != 1) throw StateError('Schedule metadata is missing');
    final next = (rows.single['revision'] as int) + 1;
    await txn.update('metadata', {'revision': next}, where: 'id = 1');
    return next;
  }

  static Map<String, List<Map<String, Object?>>> _decodePayload(
    String payload,
  ) {
    final decoded = jsonDecode(payload);
    if (decoded is! Map<String, dynamic> ||
        decoded['schemaVersion'] != 1 ||
        decoded['tables'] is! Map<String, dynamic>) {
      throw const FormatException('Unsupported timetable payload');
    }
    final tables = decoded['tables'] as Map<String, dynamic>;
    if (tables.length != _scheduleTables.length ||
        !_scheduleTables.every(tables.containsKey)) {
      throw const FormatException('Incomplete timetable payload');
    }
    final restored = <String, List<Map<String, Object?>>>{};
    for (final table in _scheduleTables) {
      final rows = tables[table];
      if (rows is! List || rows.any((row) => row is! Map<String, dynamic>)) {
        throw FormatException('Invalid timetable rows: $table');
      }
      restored[table] = [
        for (final row in rows) Map<String, Object?>.from(row as Map),
      ];
    }
    return restored;
  }

  static Future<void> _restorePayload(
    DatabaseExecutor txn,
    String payload,
  ) async {
    final restored = _decodePayload(payload);
    await _clearRows(txn);
    for (final table in _scheduleTables) {
      for (final row in restored[table]!) {
        await txn.insert(table, row);
      }
    }
    await _readSnapshot(txn);
  }

  static Future<void> _switchWithin(DatabaseExecutor txn, String id) async {
    final rows = await txn.query(
      'timetables',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.length != 1) throw StateError('Timetable does not exist: $id');
    if (await _activeId(txn) == id) return;
    await _archiveActive(txn);
    await _restorePayload(txn, rows.single['payload'] as String);
    await _incrementRevision(txn);
    await txn.update('active_timetable', {
      'timetable_id': id,
    }, where: 'singleton = 1');
  }

  Future<TimetableState> switchTimetable(String id) =>
      _database.transaction((txn) async {
        await _switchWithin(txn, id);
        return _readState(txn);
      });

  static String _checkedName(
    String name,
    List<Map<String, Object?>> rows, {
    String? exceptId,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.runes.length > 24) {
      throw ArgumentError.value(name, 'name', 'Use 1 to 24 characters');
    }
    if (rows.any(
      (row) =>
          row['id'] != exceptId &&
          (row['name'] as String).toLowerCase() == trimmed.toLowerCase(),
    )) {
      throw ArgumentError.value(name, 'name', 'Timetable name already exists');
    }
    return trimmed;
  }

  Future<TimetableState> createTimetable(
    String id,
    String name, {
    bool copyCurrent = false,
  }) => _database.transaction((txn) async {
    final rows = await _catalog(txn);
    if (id.trim().isEmpty || rows.any((row) => row['id'] == id)) {
      throw ArgumentError.value(id, 'id', 'Timetable ID must be unique');
    }
    final checkedName = _checkedName(name, rows);
    await _readSnapshot(txn);
    final payload = copyCurrent
        ? await _encodeRows(txn)
        : jsonEncode({
            'schemaVersion': 1,
            'tables': {for (final table in _scheduleTables) table: []},
          });
    await txn.insert('timetables', {
      'id': id,
      'name': checkedName,
      'payload': payload,
      'created_order': rows.isEmpty
          ? 0
          : (rows.last['created_order'] as int) + 1,
    });
    await _switchWithin(txn, id);
    return _readState(txn);
  });

  Future<TimetableState> renameTimetable(String id, String name) =>
      _database.transaction((txn) async {
        final rows = await _catalog(txn);
        if (!rows.any((row) => row['id'] == id)) {
          throw StateError('Timetable does not exist: $id');
        }
        final checkedName = _checkedName(name, rows, exceptId: id);
        await txn.update(
          'timetables',
          {'name': checkedName},
          where: 'id = ?',
          whereArgs: [id],
        );
        await _incrementRevision(txn);
        return _readState(txn);
      });

  Future<TimetableState> deleteTimetable(String id) =>
      _database.transaction((txn) async {
        final rows = await _catalog(txn);
        if (!rows.any((row) => row['id'] == id)) {
          throw StateError('Timetable does not exist: $id');
        }
        if (rows.length == 1) throw StateError('Cannot delete last timetable');
        if (await _activeId(txn) == id) {
          final next = rows.firstWhere((row) => row['id'] != id);
          await _switchWithin(txn, next['id'] as String);
        } else {
          await _incrementRevision(txn);
        }
        await txn.delete('timetables', where: 'id = ?', whereArgs: [id]);
        return _readState(txn);
      });

  Future<Database> _preferencesDatabase() async {
    final opening = _preferencesOpening ??= _factory.openDatabase(
      path.join(path.dirname(_database.path), 'ruqiclass_preferences.db'),
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) => db.execute(
          'CREATE TABLE preferences (id INTEGER PRIMARY KEY CHECK (id = 1), value TEXT NOT NULL)',
        ),
        onDowngrade: (db, oldVersion, newVersion) async {
          throw StateError('Local preferences are newer than supported');
        },
      ),
    );
    try {
      return await opening;
    } catch (_) {
      _preferencesOpening = null;
      rethrow;
    }
  }

  Future<LocalPreferences> loadPreferences() async {
    final db = await _preferencesDatabase();
    final rows = await db.query('preferences', where: 'id = 1');
    return rows.isEmpty
        ? const LocalPreferences()
        : LocalPreferences.fromJson(
            jsonDecode(rows.single['value'] as String) as Map<String, dynamic>,
          );
  }

  Future<void> savePreferences(LocalPreferences preferences) async {
    preferences.validate();
    final db = await _preferencesDatabase();
    await db.insert('preferences', {
      'id': 1,
      'value': jsonEncode(preferences.toJson()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> close() async {
    final opening = _preferencesOpening;
    try {
      if (opening != null) await (await opening).close();
    } finally {
      await _database.close();
    }
  }
}

WeekPattern _weekPatternFromRow(Map<String, Object?> row) {
  final start = row['week_start'] as int;
  final end = row['week_end'] as int;
  return switch (row['week_kind'] as String) {
    'range' => WeekPattern.range(start, end),
    'odd' => WeekPattern.odd(start, end),
    'even' => WeekPattern.even(start, end),
    'custom' => WeekPattern.custom(
      (jsonDecode(row['custom_weeks_json'] as String) as List<dynamic>)
          .cast<int>()
          .toSet(),
    ),
    final unknown => throw StateError('Unknown teaching week kind: $unknown'),
  };
}

OccurrenceChange _changeFromRow(Map<String, Object?> row) {
  final ruleId = row['rule_id'] as String;
  final originalDate = CalendarDate.parse(row['original_date'] as String);
  final revision = row['change_revision'] as int;
  if (row['origin_id'] != '$ruleId@${originalDate.iso}') {
    throw StateError('Occurrence change has a mismatched original identity');
  }
  switch (row['kind'] as String) {
    case 'cancel':
      return OccurrenceChange.cancel(
        ruleId: ruleId,
        originalDate: originalDate,
        revision: revision,
      );
    case 'replace':
      return OccurrenceChange.replace(
        ruleId: ruleId,
        originalDate: originalDate,
        revision: revision,
        actualDate: row['actual_date'] == null
            ? null
            : CalendarDate.parse(row['actual_date'] as String),
        startMinute: row['start_minute'] as int?,
        endMinute: row['end_minute'] as int?,
        teacherOverride: row['teacher_override'] as String?,
        roomOverride: row['room_override'] as String?,
      );
    default:
      throw StateError('Unknown occurrence change kind: ${row['kind']}');
  }
}
