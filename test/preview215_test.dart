import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:ruqiclass_p0/preview_notice.dart';

void main() {
  setUpAll(sqfliteFfiInit);
  test('profile background and preview count survive preference edits', () {
    final source = const LocalPreferences().copyWith(
      profileBackgroundPhoto: 'wallpaper-demo.jpg',
      preview215Seen: 2,
    );
    source.validate();
    final restored = LocalPreferences.fromJson(source.toJson())
        .copyWith(nickname: '测试');
    expect(restored.profileBackgroundPhoto, source.profileBackgroundPhoto);
    expect(restored.preview215Seen, 2);
    expect(
      restored
          .copyWith(clearProfileBackgroundPhoto: true)
          .profileBackgroundPhoto,
      isNull,
    );
  });
  testWidgets('first three launches wait five seconds and then stop showing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late P2Store store;
    await tester.runAsync(() async {
      final repo = await SqliteScheduleRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      await repo.savePreferences(const LocalPreferences());
      store = P2Store(openRepository: () async => repo);
      await store.load();
    });
    addTearDown(store.dispose);
    for (var launch = 0; launch < 4; launch++) {
      await tester.pumpWidget(
        MaterialApp(
          home: PreviewNoticeGate(
            key: ValueKey(launch),
            store: store,
            child: const Scaffold(body: Text('已进入课汐')),
          ),
        ),
      );
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pump();
      if (launch < 3) {
        expect(find.text('此提示页面还会显示 ${2 - launch} 次'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(find.byKey(const Key('preview-confirm')))
              .onPressed,
          isNull,
        );
        await tester.pump(const Duration(seconds: 5));
        await tester.tap(find.byKey(const Key('preview-confirm')));
        await tester.pump();
      }
      expect(find.text('已进入课汐'), findsOneWidget);
      expect(store.preferences.preview215Seen, (launch + 1).clamp(0, 3));
    }
    await tester.pumpWidget(const SizedBox());
  });
}
