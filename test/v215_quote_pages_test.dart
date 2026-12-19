import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:ruqiclass_p0/p2_quote_header.dart';
import 'package:ruqiclass_p0/p2_quote_history.dart';
import 'package:ruqiclass_p0/p2_my.dart';

Future<P2Store> fixture(WidgetTester t) async {
  final folder = Directory.systemTemp.createTempSync('v215_quote_pages_');
  final store = P2Store(
    openRepository: () => SqliteScheduleRepository.open(
      path: '${folder.path}/schedule.db',
      factory: databaseFactoryFfi,
    ),
    now: () => DateTime(2026, 10, 8),
  );
  await t.runAsync(store.load);
  addTearDown(() async {
    await t.pumpWidget(const SizedBox());
    store.dispose();
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    folder.deleteSync(recursive: true);
  });
  return store;
}

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets(
    'a repeated current sentence returns to the front of recent history',
    (t) async {
      final store = await fixture(t);
      await t.runAsync(
        () => store.savePreferences(
          store.preferences.copyWith(
            quoteId: 'q001',
            quoteHistory: ['q002', 'q001'],
            quoteAppearances: {'q001': 2, 'q002': 1},
            quoteLegacyIds: [],
          ),
        ),
      );
      expect(store.unlockedQuotes.map((q) => q.id).toList(), ['q001', 'q002']);
    },
  );
  testWidgets(
    'home quote details show progress and history without consuming swaps',
    (t) async {
      final store = await fixture(t);
      final before = store.preferences.toJson();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: P2QuoteHeader(store: store)),
        ),
      );
      await t.tap(find.byKey(const Key('quote-full-open')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('quote-full-body')), findsOneWidget);
      expect(find.byKey(const Key('quote-detail-count')), findsOneWidget);
      expect(find.text('已解锁 1 / 467 句'), findsOneWidget);
      await t.tap(find.byKey(const Key('quote-history-open')));
      await t.pumpAndSettle();
      expect(
        find.byKey(Key('quote-history-${store.currentQuote!.id}')),
        findsOneWidget,
      );
      expect(find.text('出现 1 次'), findsOneWidget);
      await t.tap(find.byKey(Key('quote-history-${store.currentQuote!.id}')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('quote-full-body')), findsOneWidget);
      expect(store.preferences.toJson(), before);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('home-shiguang')), findsOneWidget);
    },
  );
  testWidgets('history stays accessible from disabled quote settings', (
    t,
  ) async {
    final store = await fixture(t);
    await t.runAsync(
      () => store.savePreferences(
        store.preferences.copyWith(quotesEnabled: false),
      ),
    );
    await t.pumpWidget(MaterialApp(home: P2QuoteSettingsPage(store: store)));
    await t.scrollUntilVisible(
      find.byKey(const Key('settings-quote-history')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.byKey(const Key('settings-quote-history')));
    await t.pumpAndSettle();
    expect(find.text('已解锁 1 / 467 句'), findsOneWidget);
    expect(store.preferences.quotesEnabled, false);
  });
  testWidgets(
    'quote detail and record list remain usable at 320dp and double text size',
    (t) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final store = await fixture(t);
      await t.pumpWidget(
        MaterialApp(
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(
              textScaler: const TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(child: P2QuoteHeader(store: store)),
          ),
        ),
      );
      await t.tap(find.byKey(const Key('quote-full-open')));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.byKey(const Key('quote-history-open')),
        220,
        scrollable: find
            .descendant(
              of: find.byType(P2QuoteDetailPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      // Let the collapsing title settle, then center the entire button.
      await t.pumpAndSettle();
      await Scrollable.ensureVisible(
        t.element(find.byKey(const Key('quote-history-open'))),
        alignment: .5,
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('quote-history-open')));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.byKey(Key('quote-history-${store.currentQuote!.id}')),
        220,
        scrollable: find
            .descendant(
              of: find.byType(P2QuoteHistoryPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(t.takeException(), isNull);
    },
  );
}
