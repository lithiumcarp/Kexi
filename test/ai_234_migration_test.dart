import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';

void main() {
  sqfliteFfiInit();
  test('version one migration preserves old ledger and chat; personal scope and timing persist', () async {
    final dir = await Directory.systemTemp.createTemp('ruqiclass_ai234_');
    final path = '${dir.path}/ai.db';
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (d, _) async {
          await d.execute(
            'CREATE TABLE settings(key TEXT PRIMARY KEY,value TEXT NOT NULL)',
          );
          await d.execute(
            'CREATE TABLE requests(id TEXT PRIMARY KEY,day TEXT NOT NULL,reserved INTEGER NOT NULL,settled INTEGER,tokens INTEGER)',
          );
          await d.execute(
            'CREATE TABLE chats(id INTEGER PRIMARY KEY AUTOINCREMENT,timetable TEXT NOT NULL,title TEXT NOT NULL,created INTEGER NOT NULL)',
          );
          await d.execute(
            'CREATE TABLE messages(id INTEGER PRIMARY KEY AUTOINCREMENT,chat INTEGER NOT NULL,role TEXT NOT NULL,text TEXT NOT NULL,effort TEXT,refs TEXT NOT NULL)',
          );
        },
      ),
    );
    await old.insert('requests', {
      'id': 'legacy',
      'day': '2026-10-14',
      'reserved': 20000,
      'settled': 18000,
      'tokens': 32,
    });
    await old.insert('chats', {
      'id': 1,
      'timetable': 't',
      'title': '旧聊天',
      'created': 0,
    });
    await old.insert('messages', {
      'chat': 1,
      'role': 'assistant',
      'text': '旧消息',
      'effort': 'medium',
      'refs': '[]',
    });
    await old.close();
    final r = await AiRepository.open(path: path, factory: databaseFactoryFfi);
    final day = DateTime.utc(2026, 10, 14);
    expect((await r.quota(day)).weekSpent, 18000);
    expect((await r.messages(1)).first['text'], '旧消息');
    expect((await r.messages(1)).first['wait_ms'], isNull);
    await r.reserve('own', day, 2000000000, personal: true);
    expect(await r.spent(day), 18000);
    await r.addMessage(
      1,
      'assistant',
      '新消息',
      waitMillis: 1234,
      thinkingObserved: true,
    );
    await r.close();
    final next = await AiRepository.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    expect((await next.messages(1)).last['wait_ms'], 1234);
    expect((await next.messages(1)).last['thinking_observed'], 1);
    expect((await next.statistics(day, personal: true))['requests'], 1);
    expect((await next.statistics(day))['requests'], 1);
    await next.close();
    final target = dir.absolute.path, root = Directory.systemTemp.absolute.path;
    if (!target.startsWith(root + Platform.pathSeparator)) {
      throw StateError('unsafe cleanup');
    }
    await dir.delete(recursive: true);
  });
}
