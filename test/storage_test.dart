import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/local_storage.dart';
import 'package:ruqiclass_p0/p2_my.dart';
import 'package:ruqiclass_p0/p2_store.dart';

Map<String, Object> usage({int cache = 4096, bool estimated = false}) => {
  'appBytes': 1024 * 1024,
  'dataBytes': 8192 + cache,
  'cacheBytes': cache,
  'courseBytes': 4096,
  'preferencesBytes': 1024,
  'avatarBytes': 2048,
  'aiBytes': 2048,
  'aiDatabaseBytes': 1536,
  'aiSupportBytes': 512,
  'measuredDataBytes': 16384,
  'measuredCacheBytes': cache,
  'clearableCacheBytes': cache ~/ 2,
  'estimated': estimated,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'allocated totals and measured file categories never mix or double count',
    () {
      final report = StorageUsage.fromMap(usage());
      expect(report.totalBytes, 1024 * 1024 + 12288);
      expect(report.userBytes, 16384);
      expect(report.otherBytes, 7168);
      expect(report.aiBytes, report.aiDatabaseBytes + report.aiSupportBytes);
      expect(report.classifiedBytes + report.otherBytes!, report.userBytes);
      expect(report.clearableCacheBytes, 2048);
      expect(report.retainedCacheBytes, 2048);
      final laggingSystem = StorageUsage.fromMap({...usage(), 'cacheBytes': 0});
      expect(laggingSystem.cacheBytes, 4096);
      expect(laggingSystem.userBytes, 16384);
      expect(
        StorageUsage.fromMap({...usage(), 'dataBytes': 10}).userBytes,
        16384,
      );
      expect(
        StorageUsage.fromMap({...usage(), 'dataBytes': 10}).otherBytes,
        7168,
      );
      expect(
        () => StorageUsage.fromMap({...usage(), 'cacheBytes': -1}),
        throwsFormatException,
      );
      expect(storageSize(0), '0 B');
      expect(storageSize(4096), '4.0 KB');
    },
  );

  test('optional channel fields are backward compatible and validated', () {
    final legacy = usage()
      ..removeWhere(
        (key, _) => const {
          'aiBytes',
          'aiDatabaseBytes',
          'aiSupportBytes',
          'measuredDataBytes',
          'clearableCacheBytes',
        }.contains(key),
      );
    final report = StorageUsage.fromMap({...legacy, 'futureField': 'ignored'});
    expect(report.hasFileMeasurement, isFalse);
    expect(report.hasAiMeasurement, isFalse);
    expect(report.userBytes, 7168);
    expect(report.otherBytes, isNull);
    expect(report.clearableCacheBytes, isNull);
    expect(report.retainedCacheBytes, isNull);
    expect(
      CacheClearResult.fromMap({'removedBytes': 3, 'failures': 0})
          .retainedBytes,
      0,
    );
    for (final entry in <Map<String, Object?>>[
      {'aiBytes': -1},
      {'aiSupportBytes': '512'},
      {'measuredDataBytes': null},
      {'clearableCacheBytes': 999999},
      {'estimated': null},
      {'appBytes': 1.5},
    ]) {
      expect(
        () => StorageUsage.fromMap({...usage(), ...entry}),
        throwsFormatException,
      );
    }
    expect(
      () => CacheClearResult.fromMap({'removedBytes': -1, 'failures': 0}),
      throwsFormatException,
    );
  });

  testWidgets(
    'clear is guarded, refreshes actual figures and reports partial failure',
    (tester) async {
      final store = P2Store();
      addTearDown(store.dispose);
      var cache = 4096;
      var clears = 0;
      var reads = 0;
      Completer<Map<String, Object>>? pending;
      var failRead = false;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        LocalStorage.channel,
        (call) async {
          if (call.method == 'read') {
            reads++;
            if (failRead) throw PlatformException(code: 'storage_failed');
            return usage(cache: cache, estimated: true);
          }
          if (call.method == 'clearCache') {
            clears++;
            return pending!.future;
          }
          throw MissingPluginException();
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          LocalStorage.channel,
          null,
        ),
      );
      await tester.pumpWidget(MaterialApp(home: P2StoragePage(store: store)));
      await tester.pumpAndSettle();
      expect(find.text('文件长度估算 · 系统占用统计暂不可用'), findsOneWidget);
      expect(find.text('可读取文件合计'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('storage-details')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('storage-details')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('storage-clear-cache')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byKey(const Key('storage-clear-cache')));
      await tester.pumpAndSettle();
      pending = Completer();
      await tester.tap(find.byKey(const Key('storage-clear-cache')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.ensureVisible(find.byKey(const Key('storage-clear-cache')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('storage-clear-cache')));
      await tester.pump();
      expect(clears, 1);
      expect(find.byKey(const Key('storage-cache-size')), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('storage-clear-cache')))
            .onPressed,
        isNull,
      );
      cache = 0;
      pending.complete({'removedBytes': 4096, 'failures': 0});
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(find.text('已清理 4.0 KB 缓存'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('storage-cache-size'))).data,
        '0 B',
      );

      // A post-clear refresh failure must retain the real operation result.
      pending = Completer();
      await tester.ensureVisible(find.byKey(const Key('storage-clear-cache')));
      await tester.tap(find.byKey(const Key('storage-clear-cache')));
      failRead = true;
      pending.complete({'removedBytes': 0, 'failures': 1});
      await tester.pumpAndSettle();
      expect(find.text('已清理 0 B，部分缓存暂时无法清理。'), findsOneWidget);
      expect(find.byKey(const Key('storage-error')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('storage-total'))).data,
        '—',
      );
      failRead = false;
      await tester.ensureVisible(find.byKey(const Key('storage-refresh')));
      await tester.tap(find.byKey(const Key('storage-refresh')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('storage-error')), findsNothing);
      expect(tester.takeException(), isNull);
      // Narrow, large text, dark mode still exposes the action by scrolling.
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: P2StoragePage(store: store),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('storage-clear-cache')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('storage-clear-cache')), findsOneWidget);
    },
  );

  testWidgets('read failure is retryable and leaving a pending read is safe', (
    tester,
  ) async {
    final store = P2Store();
    addTearDown(store.dispose);
    var retry = false;
    final pending = Completer<Map<String, Object>>();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      LocalStorage.channel,
      (call) async {
        if (!retry) throw PlatformException(code: 'storage_failed');
        return pending.future;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        LocalStorage.channel,
        null,
      ),
    );
    await tester.pumpWidget(MaterialApp(home: P2StoragePage(store: store)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('storage-error')), findsOneWidget);
    retry = true;
    await tester.tap(find.byKey(const Key('storage-refresh')));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    pending.complete(usage());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('AI, retained cache and allocated figures have honest labels', (
    tester,
  ) async {
    final store = P2Store();
    addTearDown(store.dispose);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      LocalStorage.channel,
      (call) async {
        if (call.method == 'read') return usage();
        return {'removedBytes': 2048, 'failures': 0, 'retainedBytes': 2048};
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        LocalStorage.channel,
        null,
      ),
    );
    await tester.pumpWidget(MaterialApp(home: P2StoragePage(store: store)));
    await tester.pumpAndSettle();
    expect(find.text('系统统计占用'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('storage-details')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('storage-details')));
    await tester.pumpAndSettle();
    expect(find.text('系统数据占用'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('storage-ai-size')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('storage-ai-size'))).data,
      '2.0 KB',
    );
    expect(find.textContaining('WAL / SHM / journal 512 B'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('storage-clear-cache')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('storage-clearable-size'))).data,
      '2.0 KB',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('storage-retained-size'))).data,
      '2.0 KB',
    );
    await tester.tap(find.byKey(const Key('storage-clear-cache')));
    await tester.pumpAndSettle();
    expect(find.textContaining('已安全保留 2.0 KB'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
