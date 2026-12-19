import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'ai_budget.dart';

class AiRepository {
  AiRepository.fromDatabase(this.db);
  final Database db;
  static Future<AiRepository> open({
    String? path,
    DatabaseFactory? factory,
  }) async {
    final f = factory ?? databaseFactory;
    final db = await f.openDatabase(
      path ?? p.join(await f.getDatabasesPath(), 'ruqiclass_ai.db'),
      options: OpenDatabaseOptions(
        version: 4,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE requests (id TEXT PRIMARY KEY, day TEXT NOT NULL, reserved INTEGER NOT NULL, settled INTEGER, tokens INTEGER, scope TEXT NOT NULL DEFAULT \'shared\')',
          );
          await db.execute(
            'CREATE TABLE chats (id INTEGER PRIMARY KEY AUTOINCREMENT, timetable TEXT NOT NULL, title TEXT NOT NULL, created INTEGER NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE messages (id INTEGER PRIMARY KEY AUTOINCREMENT, chat INTEGER NOT NULL, role TEXT NOT NULL, text TEXT NOT NULL, effort TEXT, refs TEXT NOT NULL, wait_ms INTEGER, thinking_observed INTEGER)',
          );
          await db.execute('CREATE INDEX messages_chat ON messages(chat,id)');
          await db.execute('ALTER TABLE messages ADD COLUMN action TEXT');
          await db.execute('ALTER TABLE messages ADD COLUMN action_id TEXT');
          await db.execute('ALTER TABLE messages ADD COLUMN sent_ms INTEGER');
        },
        onUpgrade: (db, old, newVersion) async {
          if (old < 2) {
            await db.execute(
              "ALTER TABLE requests ADD COLUMN scope TEXT NOT NULL DEFAULT 'shared'",
            );
            await db.execute('ALTER TABLE messages ADD COLUMN wait_ms INTEGER');
            await db.execute(
              'ALTER TABLE messages ADD COLUMN thinking_observed INTEGER',
            );
          }
          if (old < 3) {
            await db.execute('ALTER TABLE messages ADD COLUMN action TEXT');
            await db.execute('ALTER TABLE messages ADD COLUMN action_id TEXT');
          }
          if (old < 4) {
            // Legacy times remain unknown rather than fabricated.
            await db.execute('ALTER TABLE messages ADD COLUMN sent_ms INTEGER');
          }
        },
        onDowngrade: (db, old, newVersion) async {
          throw StateError('AI数据库版本不支持，原数据已保留。');
        },
      ),
    );
    return AiRepository.fromDatabase(db);
  }

  Future<Map<String, dynamic>> settings() async {
    final rows = await db.query(
      'settings',
      where: 'key=?',
      whereArgs: ['preferences'],
    );
    if (rows.isEmpty) return {};
    return Map<String, dynamic>.from(
      jsonDecode(rows.single['value'] as String) as Map,
    );
  }

  Future<void> saveSettings(Map<String, dynamic> settings) async {
    await db.insert('settings', {
      'key': 'preferences',
      'value': jsonEncode(settings),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String> _day(
    DatabaseExecutor tx,
    DateTime now, {
    bool advance = true,
  }) async {
    final next = aiDay(now);
    final rows = await tx.query(
      'settings',
      where: 'key=?',
      whereArgs: ['latestDay'],
    );
    final previous = rows.isEmpty ? '' : rows.single['value'] as String;
    if (previous.compareTo(next) >= 0) return previous;
    if (!advance) return previous.isEmpty ? next : previous;
    await tx.insert('settings', {
      'key': 'latestDay',
      'value': next,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return next;
  }

  /// First trusted sync repairs legacy future dates without forgiving spending.
  /// Later backwards network dates fail closed instead of creating a fresh day.
  Future<void> acceptTrustedTime(DateTime now) => db.transaction((tx) async {
    final day = aiDay(now);
    final rows = await tx.query(
      'settings',
      where: 'key=?',
      whereArgs: ['trustedDay'],
    );
    final previous = rows.isEmpty ? null : rows.single['value'] as String;
    if (previous != null && previous.compareTo(day) > 0) {
      throw StateError('校准时间与上次记录不一致，请稍后重试。');
    }
    if (previous == null) {
      await tx.update(
        'requests',
        {'day': day},
        where: "scope='shared' AND day>?",
        whereArgs: [day],
      );
    }
    for (final name in ['latestDay', 'trustedDay']) {
      await tx.insert('settings', {
        'key': name,
        'value': day,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  });

  Future<int> _spent(DatabaseExecutor tx, String day) async =>
      (await tx.rawQuery(
            'SELECT COALESCE(SUM(COALESCE(settled,reserved)),0) AS cost FROM requests WHERE scope=\'shared\' AND day=?',
            [day],
          )).single['cost']
          as int;
  Future<int> _weekSpent(DatabaseExecutor tx, String day) async {
    final monday = aiWeekStart(day);
    final next = DateTime.parse('${monday}T00:00:00Z')
        .add(const Duration(days: 7))
        .toIso8601String()
        .substring(0, 10);
    return (await tx.rawQuery(
          'SELECT COALESCE(SUM(COALESCE(settled,reserved)),0) AS cost FROM requests WHERE scope=\'shared\' AND day>=? AND day<?',
          [monday, next],
        )).single['cost']
        as int;
  }

  Future<AiQuotaSnapshot> quota(DateTime now, {bool advance = true}) =>
      db.transaction((tx) async {
        final day = await _day(tx, now, advance: advance);
        return AiQuotaSnapshot(
          day,
          await _spent(tx, day),
          await _weekSpent(tx, day),
        );
      });
  Future<int> spent(DateTime now) async => (await quota(now)).daySpent;
  Future<Map<String, Object?>> statistics(
    DateTime now, {
    bool personal = false,
    bool advance = true,
  }) => db.transaction((tx) async {
    final day = personal ? aiDay(now) : await _day(tx, now, advance: advance);
    return (await tx.rawQuery(
      'SELECT COUNT(*) AS requests, COALESCE(SUM(tokens),0) AS tokens, COALESCE(SUM(CASE WHEN settled IS NULL THEN reserved ELSE 0 END),0) AS pending FROM requests WHERE scope=? AND day=?',
      [personal ? 'personal' : 'shared', day],
    )).single;
  });
  Future<void> reserve(
    String id,
    DateTime now,
    int nanos, {
    bool personal = false,
  }) => db.transaction((tx) async {
    if (nanos <= 0) throw ArgumentError('Invalid reservation');
    final existing = await tx.query('requests', where: 'id=?', whereArgs: [id]);
    if (existing.isNotEmpty) throw StateError('请求已经存在，请勿重复发送。');
    final day = personal ? aiDay(now) : await _day(tx, now);
    if (!personal && await _spent(tx, day) + nanos > aiBudgetNanos) {
      throw StateError('今日额度不足，请缩短对话或明日再用。');
    }
    if (!personal && await _weekSpent(tx, day) + nanos > aiWeeklyBudgetNanos) {
      throw StateError('本周额度不足，请缩短对话或下周再用。');
    }
    await tx.insert('requests', {
      'id': id,
      'day': day,
      'reserved': nanos,
      'scope': personal ? 'personal' : 'shared',
    });
  });
  Future<void> settle(String id, AiUsage usage) async {
    await db.update(
      'requests',
      {'settled': usage.costNanos, 'tokens': usage.tokens},
      where: 'id=? AND settled IS NULL',
      whereArgs: [id],
    );
  }

  Future<int> createChat(String timetable, String title) => db.insert('chats', {
    'timetable': timetable,
    'title': title,
    'created': DateTime.now().millisecondsSinceEpoch,
  });
  Future<List<Map<String, Object?>>> chats(String timetable) => db.query(
    'chats',
    where: 'timetable=?',
    whereArgs: [timetable],
    orderBy: 'id DESC',
  );
  Future<bool> hasUserMessages() async =>
      (await db.rawQuery("SELECT 1 FROM messages WHERE role = 'user' LIMIT 1"))
          .isNotEmpty;
  Future<List<Map<String, Object?>>> messages(int chat) =>
      db.query('messages', where: 'chat=?', whereArgs: [chat], orderBy: 'id');
  Future<void> addMessage(
    int chat,
    String role,
    String text, {
    String? effort,
    List<Map<String, dynamic>> refs = const [],
    int? waitMillis,
    bool? thinkingObserved,
    Map<String, dynamic>? action,
    DateTime? sentAt,
  }) async {
    await db.insert('messages', {
      'chat': chat,
      'role': role,
      'text': text,
      'sent_ms': (sentAt ?? DateTime.now()).millisecondsSinceEpoch,
      'effort': effort,
      'refs': jsonEncode(refs),
      'action': action == null ? null : jsonEncode(action),
      'action_id': action?['id'],
      'wait_ms': waitMillis,
      'thinking_observed': thinkingObserved == null
          ? null
          : (thinkingObserved ? 1 : 0),
    });
    if (role == 'user') {
      final count = Sqflite.firstIntValue(
        await db.rawQuery(
          'SELECT COUNT(*) FROM messages WHERE chat=? AND role=?',
          [chat, 'user'],
        ),
      );
      if (count == 1) {
        await db.update(
          'chats',
          {'title': text.length > 24 ? '${text.substring(0, 24)}…' : text},
          where: 'id=?',
          whereArgs: [chat],
        );
      }
    }
  }

  Future<void> deleteChat(int chat) => db.transaction((tx) async {
    await tx.delete('messages', where: 'chat=?', whereArgs: [chat]);
    await tx.delete('chats', where: 'id=?', whereArgs: [chat]);
  });
  Future<void> updateAction(Map<String, dynamic> action) => db
      .update(
        'messages',
        {'action': jsonEncode(action)},
        where: 'action_id=?',
        whereArgs: [action['id']],
      )
      .then((_) {});
  Future<void> clearChats() => db.transaction((tx) async {
    await tx.delete('messages');
    await tx.delete('chats');
  });
  Future<void> close() => db.close();
}
