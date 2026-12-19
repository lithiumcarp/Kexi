import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_my.dart';
import 'package:ruqiclass_p0/p2_store.dart';

void main() {
  setUpAll(sqfliteFfiInit);
  test(
    'old preferences enable daily Shiguang without changing other choices',
    () {
      final json = const LocalPreferences(frostedGlass: false).toJson()
        ..remove('quotesEnabled')
        ..remove('quoteCadence');
      final read = LocalPreferences.fromJson(json).toJson();
      expect(read['quotesEnabled'], true);
      expect(read['quoteCadence'], 'daily');
      expect(read['frostedGlass'], false);
    },
  );
  testWidgets('settings provide an independent Shiguang module', (
    tester,
  ) async {
    final folder = Directory.systemTemp.createTempSync('shiguang_module_');
    final store = P2Store(
      openRepository: () => SqliteScheduleRepository.open(
        path: '${folder.path}/schedule.db',
        factory: databaseFactoryFfi,
      ),
    );
    await tester.runAsync(store.load);
    await tester.pumpWidget(
      MaterialApp(
        home: P2SettingsPage(store: store, openPage: (_) async {}),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings-shiguang')),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('settings-shiguang')), findsOneWidget);
    expect(find.text('拾光一语'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    folder.deleteSync(recursive: true);
  });
}
