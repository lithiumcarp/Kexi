import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

/// Schema v5 -> v6: university free-time meetings and subject icons.
///
/// * `meeting_rules.slot_id` becomes nullable and the rule gains optional
///   `start_minute` / `end_minute` (explicit time wins over the slot).
/// * `courses.icon_key` (nullable) stores a subject icon asset key.
/// * `schema_migrations` keeps an audit row: from/to, time, backup file name,
///   SHA-256 of the pre-migration file and a semantic digest before/after.
///
/// The rebuild of `meeting_rules` follows SQLite's documented 12-step table
/// change procedure, so it runs with foreign keys disabled (the caller opens
/// the database without enabling them while user_version < 6) and verifies
/// `PRAGMA foreign_key_check` before the opening transaction commits. Every
/// existing ID, slot reference, week rule and override is copied verbatim.
class SchemaV6Migration {
  const SchemaV6Migration._();

  static const version = 6;

  static Future<Set<String>> _columns(DatabaseExecutor db, String table) async =>
      {
        for (final c in await db.rawQuery('PRAGMA table_info($table)'))
          c['name'] as String,
      };

  static Future<void> apply(DatabaseExecutor db) async {
    final before = await semanticDigest(db, includeIcons: false);
    // Idempotent against partially-upgraded/hand-downgraded files.
    final ruleColumns = await _columns(db, 'meeting_rules');
    final carriesTime =
        ruleColumns.contains('start_minute') && ruleColumns.contains('end_minute');
    await db.execute('DROP TABLE IF EXISTS meeting_rules_v6');
    await db.execute('''
      CREATE TABLE meeting_rules_v6 (
        id TEXT PRIMARY KEY,
        course_id TEXT NOT NULL REFERENCES courses(id),
        weekday INTEGER NOT NULL CHECK (weekday BETWEEN 1 AND 7),
        slot_id TEXT REFERENCES period_slots(id),
        week_kind TEXT NOT NULL,
        week_start INTEGER NOT NULL,
        week_end INTEGER NOT NULL,
        custom_weeks_json TEXT NOT NULL,
        teacher_override TEXT,
        room_override TEXT,
        start_minute INTEGER,
        end_minute INTEGER,
        CHECK ((start_minute IS NULL) = (end_minute IS NULL)),
        CHECK (start_minute IS NULL OR
               (start_minute >= 0 AND start_minute < end_minute AND end_minute <= 1440)),
        CHECK (slot_id IS NOT NULL OR start_minute IS NOT NULL)
      )
    ''');
    await db.execute('''
      INSERT INTO meeting_rules_v6 (id, course_id, weekday, slot_id, week_kind,
        week_start, week_end, custom_weeks_json, teacher_override, room_override,
        start_minute, end_minute)
      SELECT id, course_id, weekday, slot_id, week_kind, week_start, week_end,
        custom_weeks_json, teacher_override, room_override,
        ${carriesTime ? 'start_minute, end_minute' : 'NULL, NULL'}
      FROM meeting_rules
    ''');
    await db.execute('DROP TABLE meeting_rules');
    await db.execute('ALTER TABLE meeting_rules_v6 RENAME TO meeting_rules');
    if (!(await _columns(db, 'courses')).contains('icon_key')) {
      await db.execute('ALTER TABLE courses ADD COLUMN icon_key TEXT');
    }
    await db.execute('''
      CREATE TABLE IF NOT EXISTS schema_migrations (
        to_version INTEGER PRIMARY KEY,
        from_version INTEGER NOT NULL,
        migrated_ms INTEGER NOT NULL,
        backup_file TEXT,
        backup_sha256 TEXT,
        digest_before TEXT NOT NULL,
        digest_after TEXT NOT NULL
      )
    ''');
    final violations = await db.rawQuery('PRAGMA foreign_key_check');
    if (violations.isNotEmpty) {
      throw StateError('v6 migration foreign key check failed; rolled back');
    }
    final after = await semanticDigest(db, includeIcons: false);
    if (after != before) {
      throw StateError('v6 migration changed schedule content; rolled back');
    }
    await db.insert('schema_migrations', {
      'to_version': version,
      'from_version': pendingFromVersion ?? 0,
      'migrated_ms': DateTime.now().millisecondsSinceEpoch,
      'backup_file': pendingBackup?.fileName,
      'backup_sha256': pendingBackup?.sha256,
      'digest_before': before,
      'digest_after': after,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Set by [prepare] for the one opening that performs the migration.
  static int? pendingFromVersion;
  static MigrationBackup? pendingBackup;

  /// Reads user_version from the SQLite header without opening the database.
  static int? fileUserVersion(String dbPath) {
    final file = File(dbPath);
    if (!file.existsSync() || file.lengthSync() < 100) return null;
    final raf = file.openSync();
    try {
      final header = raf.readSync(100);
      if (ascii.decode(header.sublist(0, 15), allowInvalid: true) !=
          'SQLite format 3') {
        return null;
      }
      return ByteData.sublistView(header).getInt32(60);
    } finally {
      raf.closeSync();
    }
  }

  /// Copies the original file (and any journal/WAL) before an upgrade. The
  /// copy is never deleted automatically; it is the user's rollback point.
  static MigrationBackup? prepare(String dbPath) {
    pendingFromVersion = null;
    pendingBackup = null;
    final from = fileUserVersion(dbPath);
    if (from == null || from < 1 || from >= version) return null;
    pendingFromVersion = from;
    final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(
      RegExp(r'[^0-9]'),
      '',
    );
    final name = '${_base(dbPath)}.v$from-before-v$version-$stamp.bak';
    final target = File('${File(dbPath).parent.path}${Platform.pathSeparator}$name');
    File(dbPath).copySync(target.path);
    for (final suffix in ['-wal', '-journal']) {
      final side = File('$dbPath$suffix');
      if (side.existsSync()) side.copySync('${target.path}$suffix');
    }
    final digest = Sha256.hex(target.readAsBytesSync());
    File('${target.path}.sha256').writeAsStringSync('$digest  $name\n');
    return pendingBackup = MigrationBackup(name, digest, from);
  }

  static String _base(String p) => p.split(RegExp(r'[\\/]')).last;

  /// Order-independent semantic content of the active schedule: row identity
  /// and every business column, excluding columns introduced by v6.
  static Future<String> semanticDigest(
    DatabaseExecutor db, {
    required bool includeIcons,
  }) async {
    final parts = <String>[];
    Future<void> add(String table, String columns, String order) async {
      final rows = await db.rawQuery('SELECT $columns FROM $table ORDER BY $order');
      parts.add('$table:${rows.length}');
      for (final row in rows) {
        parts.add(jsonEncode(row.values.toList()));
      }
    }

    await add('terms', 'id, first_monday, total_weeks', 'id');
    await add(
      'period_slots',
      'id, label, start_minute, end_minute, display_order',
      'id',
    );
    await add(
      'courses',
      includeIcons
          ? 'id, full_name, short_name, teacher, room, color_value, icon_key'
          : 'id, full_name, short_name, teacher, room, color_value',
      'id',
    );
    await add(
      'meeting_rules',
      'id, course_id, weekday, slot_id, week_kind, week_start, week_end, '
          'custom_weeks_json, teacher_override, room_override',
      'id',
    );
    await add(
      'occurrence_changes',
      'origin_id, rule_id, original_date, change_revision, kind, actual_date, '
          'start_minute, end_minute, teacher_override, room_override',
      'origin_id',
    );
    await add(
      'added_occurrences',
      'id, course_id, actual_date, start_minute, end_minute, '
          'teacher_override, room_override',
      'id',
    );
    final hasCatalog = (await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='timetables'",
    )).isNotEmpty;
    if (hasCatalog) {
      await add('timetables', 'id, name, created_order, length(payload)', 'id');
      await add('active_timetable', 'timetable_id', 'singleton');
    }
    await add('metadata', 'revision', 'id');
    return Sha256.hex(utf8.encode(parts.join('\n')));
  }
}

class MigrationBackup {
  const MigrationBackup(this.fileName, this.sha256, this.fromVersion);
  final String fileName;
  final String sha256;
  final int fromVersion;
}

/// Minimal SHA-256 (FIPS 180-4) so the migration audit needs no new package.
class Sha256 {
  static const _k = <int>[
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
    0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
    0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
    0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
    0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
    0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];

  static String hex(List<int> data) {
    final h = <int>[
      0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
      0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
    ];
    final bitLength = data.length * 8;
    final padded = BytesBuilder(copy: false)
      ..add(data)
      ..addByte(0x80);
    var len = data.length + 1;
    while (len % 64 != 56) {
      padded.addByte(0);
      len++;
    }
    final lenBytes = ByteData(8)..setUint64(0, bitLength);
    padded.add(lenBytes.buffer.asUint8List());
    final bytes = padded.toBytes();
    final w = List<int>.filled(64, 0);
    int rotr(int x, int n) => ((x >>> n) | (x << (32 - n))) & 0xffffffff;
    for (var chunk = 0; chunk < bytes.length; chunk += 64) {
      final view = ByteData.sublistView(bytes, chunk, chunk + 64);
      for (var i = 0; i < 16; i++) {
        w[i] = view.getUint32(i * 4);
      }
      for (var i = 16; i < 64; i++) {
        final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }
      var a = h[0], b = h[1], c = h[2], d = h[3];
      var e = h[4], f = h[5], g = h[6], hh = h[7];
      for (var i = 0; i < 64; i++) {
        final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final t1 = (hh + s1 + ch + _k[i] + w[i]) & 0xffffffff;
        final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final t2 = (s0 + maj) & 0xffffffff;
        hh = g;
        g = f;
        f = e;
        e = (d + t1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (t1 + t2) & 0xffffffff;
      }
      h[0] = (h[0] + a) & 0xffffffff;
      h[1] = (h[1] + b) & 0xffffffff;
      h[2] = (h[2] + c) & 0xffffffff;
      h[3] = (h[3] + d) & 0xffffffff;
      h[4] = (h[4] + e) & 0xffffffff;
      h[5] = (h[5] + f) & 0xffffffff;
      h[6] = (h[6] + g) & 0xffffffff;
      h[7] = (h[7] + hh) & 0xffffffff;
    }
    return h.map((v) => v.toRadixString(16).padLeft(8, '0')).join();
  }
}
