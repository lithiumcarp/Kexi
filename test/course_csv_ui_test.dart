import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/csv_backup.dart';
import 'package:ruqiclass_p0/importing/import_document.dart';
import 'package:ruqiclass_p0/local_csv.dart';
import 'package:ruqiclass_p0/p2_backup.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'csv_backup_test.dart' show backupFixture;

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets('editable export uses the save picker and handles cancellation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(700, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late P2Store store;
    await tester.runAsync(() async {
      final repo = await SqliteScheduleRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      await repo.save(CsvBackup.forRestore(backupFixture(), await repo.load()));
      store = P2Store(openRepository: () async => repo);
      await store.load();
    });
    addTearDown(store.dispose);
    var saved = false;
    String? csv;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      LocalCsv.channel,
      (call) async {
        expect(call.method, 'export');
        csv = (call.arguments as Map)['text'] as String;
        return saved;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        LocalCsv.channel,
        null,
      ),
    );
    await tester.pumpWidget(MaterialApp(home: P2BackupPage(store: store)));
    await tester.pumpAndSettle();
    final button = find.byKey(const Key('course-csv-export'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(csv, isNotNull);
    expect(find.textContaining('课程CSV已导出'), findsNothing);
    saved = true;
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.textContaining('课程CSV已导出'), findsOneWidget);
    final parsed = parseSmartImport(
      SmartImportRequest(name: '课程.csv', text: csv!),
    );
    expect(parsed.rows, isNotEmpty);
    expect(parsed.rows.every((row) => row.issues.isEmpty), isTrue);
    expect(store.snapshot!.changes.length, 2);
  });
}
