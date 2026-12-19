import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/csv_backup.dart';
import 'package:ruqiclass_p0/local_csv.dart';
import 'package:ruqiclass_p0/p2_backup.dart';
import 'package:ruqiclass_p0/p2_csv_import.dart';
import 'package:ruqiclass_p0/p2_store.dart';

import 'import_ui_helpers.dart';
import 'multiple_timetables_test.dart' show multiSample;

class PendingCsv extends LocalCsv {
  final selected = Completer<CsvDocument?>();
  @override
  Future<CsvDocument?> pick() => selected.future;
}

void main() {
  setUpAll(sqfliteFfiInit);
  for (final backup in [false, true]) {
    testWidgets(
      '${backup ? 'backup' : 'course CSV'} refuses target switch while picker is pending',
      (t) async {
        final dir = Directory.systemTemp.createTempSync('csv_target_');
        late P2Store store;
        await t.runAsync(() async {
          final repo = await SqliteScheduleRepository.open(
            path: '${dir.path}/ruqiclass.db',
            factory: databaseFactoryFfi,
          );
          await repo.save(multiSample());
          store = P2Store(openRepository: () async => repo);
          await store.load();
        });
        addTearDown(() async {
          await t.pumpWidget(const SizedBox.shrink());
          store.dispose();
          await t.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds: 60));
            dir.deleteSync(recursive: true);
          });
        });
        final files = PendingCsv();
        await t.pumpWidget(
          MaterialApp(
            home: backup
                ? P2BackupPage(store: store, files: files)
                : P2CsvImportPage(store: store, files: files),
          ),
        );
        await t.pumpAndSettle();
        final pick = find.byKey(Key(backup ? 'backup-pick' : 'csv-pick'));
        await t.ensureVisible(pick);
        await t.tap(pick);
        if (backup) {
          await t.pumpAndSettle();
          await t.tap(find.byKey(const Key('csv-pick')));
        }
        await t.pump();
        await t.runAsync(() => store.createTimetable('副课表', copyCurrent: true));
        final before = store.snapshot!.revision;
        files.selected.complete(
          CsvDocument(
            '合成.csv',
            backup
                ? CsvBackup.encode(multiSample())
                : '课程名称,星期,课时,教学周,教师,教室\n新增课程,周二,1,1-20,,\n',
            'UTF-8',
          ),
        );
        await waitForImport(t);
        expect(find.textContaining('当前课表已变化'), findsOneWidget);
        expect(store.snapshot!.revision, before);
        expect(store.snapshot!.courses.single.fullName, '合成原课程');
        expect(t.takeException(), isNull);
      },
    );
  }
}
