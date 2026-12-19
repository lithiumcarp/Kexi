import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';

void main() {
  sqfliteFfiInit();
  test('v3 upgrade retains spending, consent, chat dates and legacy unknown message times', () async {
    final dir = await Directory.systemTemp.createTemp('ai254-');
    final path = '${dir.path}/chat.db';
    final old = await AiRepository.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    await old.saveSettings({'consent': true});
    final chat = await old.createChat('test', '原有聊天');
    final created = (await old.chats('test')).single['created'];
    await old.addMessage(chat, 'user', '旧消息');
    await old.reserve('old', DateTime(2026, 10, 19), 12345);
    await old.db.execute('ALTER TABLE messages DROP COLUMN sent_ms');
    await old.db.execute('PRAGMA user_version=3');
    await old.close();
    final next = await AiRepository.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    expect((await next.settings())['consent'], true);
    expect((await next.chats('test')).single['created'], created);
    expect((await next.messages(chat)).single['sent_ms'], isNull);
    expect(await next.spent(DateTime(2026, 10, 19)), 12345);
    final sent = DateTime(2026, 10, 19, 15, 2);
    await next.addMessage(chat, 'assistant', '新消息', sentAt: sent);
    expect(
      (await next.messages(chat)).last['sent_ms'],
      sent.millisecondsSinceEpoch,
    );
    await next.close();
    if (!dir.absolute.path.startsWith(
      '${Directory.systemTemp.absolute.path}${Platform.pathSeparator}',
    )) {
      throw StateError('unsafe cleanup');
    }
    await dir.delete(recursive: true);
  });
}
