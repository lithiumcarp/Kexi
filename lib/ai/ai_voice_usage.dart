import 'dart:convert';
import 'dart:io';

import 'package:sqflite/sqflite.dart';

/// Only cumulative reported ASR counts; contains no transcript, audio or keys.
class AiVoiceUsage {
  static Future<void> _queue = Future<void>.value();
  static Future<void> record(int input, int output, int milliseconds) {
    final done = _queue.then((_) async {
      final file = File('${await getDatabasesPath()}/ai_voice_usage.json');
      Map<String, dynamic> data = {};
      if (await file.exists()) {
        // Preserve an unreadable file rather than resetting counters.
        data = Map<String, dynamic>.from(
          jsonDecode(await file.readAsString()) as Map,
        );
      }
      final today = DateTime.now().toIso8601String().substring(0, 10);
      final row = Map<String, dynamic>.from(data[today] as Map? ?? const {});
      for (final entry in {
        'input': input,
        'output': output,
        'milliseconds': milliseconds,
      }.entries) {
        row[entry.key] = ((row[entry.key] as num?)?.toInt() ?? 0) + entry.value;
      }
      data[today] = row;
      final oldest = DateTime.now()
          .subtract(const Duration(days: 90))
          .toIso8601String()
          .substring(0, 10);
      data.removeWhere((key, _) => key.compareTo(oldest) < 0);
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(jsonEncode(data), flush: true);
      await temp.rename(file.path);
    });
    _queue = done.catchError((Object _) {});
    return done;
  }
}
