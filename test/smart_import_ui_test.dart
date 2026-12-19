import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/local_csv.dart';
import 'package:ruqiclass_p0/p2_csv_import.dart';
import 'package:ruqiclass_p0/p2_setup.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'import_ui_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  Future<P2Store> storeFor(WidgetTester tester) async {
    late P2Store store;
    await tester.runAsync(() async {
      final repo = await SqliteScheduleRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      store = P2Store(openRepository: () async => repo);
      await store.load();
    });
    addTearDown(store.dispose);
    tester.view.physicalSize = const Size(700, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    return store;
  }

  testWidgets(
    'welcome has one file-first import entry and no separate restore button',
    (tester) async {
      final store = await storeFor(tester);
      var picks = 0;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(LocalCsv.channel, (call) async {
        if (call.method == 'pick') picks++;
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(LocalCsv.channel, null),
      );
      await tester.pumpWidget(MaterialApp(home: P2Setup(store: store)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('setup-restore-backup')), findsNothing);
      await tester.tap(find.byKey(const Key('setup-entry-csv')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('csv-pick')), findsOneWidget);
      expect(picks, 1, reason: 'one tap on welcome opens the system picker');
      expect(store.snapshot!.term, isNull);
    },
  );
  testWidgets(
    'unknown clock CSV reads before term setup and requests only missing calendar',
    (tester) async {
      final store = await storeFor(tester);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(LocalCsv.channel, (call) async {
            if (call.method == 'pick') {
              return {
                'name': 'external.csv',
                'encoding': 'UTF-8',
                'text': 'Course Name,Day,Start Time,End Time,Weeks\nMath,Monday,08:30,10:00,1-16\n',
              };
            }
            return true;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(LocalCsv.channel, null),
      );
      await tester.pumpWidget(MaterialApp(home: P2CsvImportPage(store: store)));
      await tester.pumpAndSettle();
      await pickImportFile(tester);
      expect(find.textContaining('external.csv'), findsWidgets);
      expect(find.byKey(const Key('import-calendar')), findsOneWidget);
      expect(find.byKey(const Key('import-school-times')), findsOneWidget);
      expect(find.textContaining('无需补充节次作息'), findsOneWidget);
      expect(find.text('建立作息'), findsNothing);
      expect(store.snapshot!.courses, isEmpty);
    },
  );
}
