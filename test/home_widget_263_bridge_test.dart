import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/home_widgets/home_widget_bridge.dart';
import 'package:ruqiclass_p0/local_preferences.dart';

import 'home_widget_263_test.dart' show sample;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  test(
    'a handled caller error never poisons the shared queue across test zones',
    () async {
      final repository = await SqliteScheduleRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      addTearDown(repository.close);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        HomeWidgetBridge.channel,
        (_) async => throw PlatformException(code: 'synthetic-widget-failure'),
      );
      addTearDown(
        () =>
            messenger.setMockMethodCallHandler(HomeWidgetBridge.channel, null),
      );
      await expectLater(
        HomeWidgetBridge.sync(
          repository: repository,
          activeTimetableId: 'default',
          preferences: const LocalPreferences(),
        ),
        throwsA(isA<PlatformException>()),
      );
    },
  );
  for (var index = 0; index < 2; index++) {
    test(
      'missing desktop plugin is a no-op in sequential test zone $index',
      () async {
        final repository = await SqliteScheduleRepository.open(
          path: inMemoryDatabasePath,
          factory: databaseFactoryFfi,
        );
        await repository.close();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(HomeWidgetBridge.channel, null);
        // A missing platform channel must return before even reading the repository.
        await HomeWidgetBridge.sync(
          repository: repository,
          activeTimetableId: 'default',
          preferences: const LocalPreferences(),
        );
      },
    );
  }
  test('publishes archived and active tables with one coherent revision and preserves active table', () async {
    final dir = await Directory.systemTemp.createTemp('home_widget_263_');
    final repository = await SqliteScheduleRepository.open(
      path: '${dir.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
    addTearDown(() async {
      await repository.close();
      await dir.delete(recursive: true);
    });
    final source = sample();
    await repository.save(
      ScheduleSnapshot(
        term: source.term,
        periods: source.periods,
        courses: source.courses,
        rules: source.rules,
        additions: source.additions,
      ),
    );
    await repository.createTimetable('second', '空白课表');
    Map<dynamic, dynamic>? payload;
    var publications = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(HomeWidgetBridge.channel, (call) async {
          if (call.method == 'publish') {
            publications++;
            payload = call.arguments as Map<dynamic, dynamic>;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(HomeWidgetBridge.channel, null),
    );
    await HomeWidgetBridge.sync(
      repository: repository,
      activeTimetableId: 'obsolete',
      preferences: const LocalPreferences(appearance: AppAppearance.dark),
      now: DateTime(2026, 10, 19),
    );
    final current = await repository.loadState();
    expect(current.activeId, 'second');
    expect(payload!['activeId'], 'second');
    expect(payload!['appearance'], 'dark');
    final tables = (payload!['tables'] as List).cast<Map<dynamic, dynamic>>();
    expect(tables.map((table) => table['id']), ['default', 'second']);
    expect((tables.first['courses'] as List).length, 3);
    expect(tables.last['courses'], isEmpty);
    expect(
      tables.every((table) => table['revision'] == current.snapshot.revision),
      isTrue,
    );
    await HomeWidgetBridge.sync(
      repository: repository,
      activeTimetableId: 'second',
      preferences: const LocalPreferences(appearance: AppAppearance.dark),
      now: DateTime(2026, 10, 19, 1),
    );
    expect(
      publications,
      1,
      reason: 'unchanged schedule and appearance reuses the published resolved cache',
    );
    await HomeWidgetBridge.sync(
      repository: repository,
      activeTimetableId: 'second',
      preferences: const LocalPreferences(appearance: AppAppearance.light),
      now: DateTime(2026, 10, 19, 1),
    );
    expect(publications, 2, reason: 'appearance changes must be published');
  });
}
