import 'package:flutter/services.dart';

class CsvDocument {
  const CsvDocument(this.name, this.text, this.encoding);
  final String name, text, encoding;
}

class LocalCsv {
  const LocalCsv();
  static const channel = MethodChannel('app.ruqiclass.carp/csv');
  Future<CsvDocument?> pick() async {
    final value = await channel.invokeMapMethod<String, dynamic>('pick');
    if (value == null) return null;
    return CsvDocument(
      value['name'] as String,
      value['text'] as String,
      value['encoding'] as String,
    );
  }

  Future<bool> saveTemplate(String text) async =>
      await channel.invokeMethod<bool>('template', {'text': text}) ?? false;
  Future<bool> saveBackup(String text, String name) async =>
      await channel.invokeMethod<bool>('export', {
        'text': text,
        'name': name,
      }) ??
      false;
}
