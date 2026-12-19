import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/shiguang_quotes.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_app.dart';
import 'package:ruqiclass_p0/p2_my.dart';
import 'package:ruqiclass_p0/p2_quote_header.dart';
import 'package:ruqiclass_p0/p2_store.dart';

import 'p2_flow_test.dart' show waitForUi;

final now = DateTime(2026, 10, 5, 9);

Future<void> settleStorage(WidgetTester tester, P2Store store) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
    if (!store.savingPreferences) {
      await tester.pumpAndSettle();
      return;
    }
  }
  throw TestFailure('Preference write did not settle');
}

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'bundled corpus has 385 unique bodies and separate original attributions',
    () {
      expect(shiguangQuotes.length, 385);
      expect(shiguangQuotes.map((q) => q.id).toSet().length, 385);
      expect(shiguangQuotes.where((q) => q.game != null).length, 75);
      for (final quote in shiguangQuotes) {
        expect(quote.text.trim(), isNotEmpty);
        expect(quote.source.trim(), isNotEmpty);
        if (quote.game != null) {
          expect(quote.attribution, '${quote.game} · ${quote.source}');
        }
      }
    },
  );

  Future<({Directory folder, Future<SqliteScheduleRepository> Function() open})>
  fixture(
    WidgetTester tester, {
    LocalPreferences preferences = const LocalPreferences(),
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final folder = Directory.systemTemp.createTempSync('shiguang_ui_');
    Future<SqliteScheduleRepository> open() => SqliteScheduleRepository.open(
      path: '${folder.path}/schedule.db',
      factory: databaseFactoryFfi,
    );
    await tester.runAsync(() async {
      final repo = await open();
      await repo.save(
        ScheduleSnapshot(
          term: TeachingTerm(
            id: 'synthetic',
            firstMonday: CalendarDate(2026, 10, 5),
            totalWeeks: 20,
          ),
        ),
      );
      await repo.savePreferences(preferences);
      await repo.close();
    });
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 80));
        folder.deleteSync(recursive: true);
      });
    });
    return (folder: folder, open: open);
  }

  for (final cadence in [
    QuoteCadence.daily,
    QuoteCadence.weekly,
    QuoteCadence.halfDay,
  ]) {
    testWidgets(
      'foreground midnight timer refreshes ${cadence.name} at the actual boundary',
      (tester) async {
        final data = await fixture(
          tester,
          preferences: LocalPreferences(quoteCadence: cadence),
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        var clock = cadence == QuoteCadence.halfDay
            ? DateTime(2026, 10, 5, 11, 59, 59)
            : cadence == QuoteCadence.daily
            ? DateTime(2026, 10, 5, 23, 59, 59)
            : DateTime(2026, 10, 11, 23, 59, 59);
        await tester.pumpWidget(
          TimetableP2App(openRepository: data.open, now: () => clock),
        );
        await waitForUi(tester, find.byKey(const Key('home-shiguang')));
        final store = tester
            .widget<P2QuoteHeader>(find.byType(P2QuoteHeader))
            .store;
        final first = store.preferences.quoteId;
        clock = cadence == QuoteCadence.halfDay
            ? DateTime(2026, 10, 5, 12)
            : DateTime(clock.year, clock.month, clock.day + 1);
        await tester.pump(const Duration(seconds: 2));
        await settleStorage(tester, store);
        final changed = store.preferences.quoteId;
        expect(changed, isNot(first));
        expect(
          store.preferences.quotePeriod,
          cadence == QuoteCadence.halfDay
              ? 'halfDay:2026-10-05:pm'
              : cadence == QuoteCadence.daily
              ? 'daily:2026-10-06'
              : 'weekly:2026-10-12',
        );
        expect(
          tester.widget<Text>(find.byKey(const Key('quote-body'))).data,
          store.currentQuote!.text,
        );
        await tester.pump(const Duration(minutes: 1));
        await settleStorage(tester, store);
        expect(store.preferences.quoteId, changed);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'APP entry rotates on real lifecycle return, not tabs or inactive focus',
    (tester) async {
      final data = await fixture(
        tester,
        preferences: const LocalPreferences(
          quoteCadence: QuoteCadence.appEntry,
        ),
      );
      await tester.pumpWidget(
        TimetableP2App(openRepository: data.open, now: () => now),
      );
      await waitForUi(tester, find.byKey(const Key('home-shiguang')));
      final store = tester
          .widget<P2QuoteHeader>(find.byType(P2QuoteHeader))
          .store;
      final first = store.preferences.quoteId;
      await tester.tap(find.byKey(const Key('p2-nav-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('p2-nav-0')));
      await tester.pumpAndSettle();
      expect(store.preferences.quoteId, first);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settleStorage(tester, store);
      expect(store.preferences.quoteId, first);
      await tester.tap(find.byKey(const Key('p2-nav-2')));
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settleStorage(tester, store);
      final returned = store.preferences.quoteId;
      expect(returned, isNot(first));
      await tester.tap(find.byKey(const Key('p2-nav-0')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('quote-body'))).data,
        store.currentQuote!.text,
      );
      // Closing and reopening the whole app is another entry.
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpWidget(
        TimetableP2App(openRepository: data.open, now: () => now),
      );
      await waitForUi(tester, find.byKey(const Key('home-shiguang')));
      final restarted = tester
          .widget<P2QuoteHeader>(find.byType(P2QuoteHeader))
          .store;
      expect(restarted.preferences.quoteId, isNot(returned));
      expect(restarted.preferences.quoteCadence, QuoteCadence.appEntry);
    },
  );

  testWidgets(
    'manual and rapid swaps mount one body and source; daily survives app restart',
    (tester) async {
      final data = await fixture(tester);
      await tester.pumpWidget(
        TimetableP2App(openRepository: data.open, now: () => now),
      );
      await waitForUi(tester, find.byKey(const Key('home-shiguang')));
      final store = tester
          .widget<P2QuoteHeader>(find.byType(P2QuoteHeader))
          .store;
      final initialAppearances = store.preferences.quoteAppearances.values
          .fold<int>(0, (sum, count) => sum + count);
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const Key('quote-next')));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 35));
        expect(find.byKey(const Key('quote-body')), findsOneWidget);
        expect(find.byKey(const Key('quote-source')), findsOneWidget);
      }
      await settleStorage(tester, store);
      final selected = store.preferences.quoteId;
      expect(store.preferences.quoteManualCount, inInclusiveRange(1, 3));
      expect(
        store.preferences.quoteAppearances.values.fold<int>(
          0,
          (sum, count) => sum + count,
        ),
        initialAppearances + store.preferences.quoteManualCount,
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('quote-body'))).data,
        store.currentQuote!.text,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpWidget(
        TimetableP2App(openRepository: data.open, now: () => now),
      );
      await waitForUi(tester, find.byKey(const Key('home-shiguang')));
      expect(
        tester
            .widget<P2QuoteHeader>(find.byType(P2QuoteHeader))
            .store
            .preferences
            .quoteId,
        selected,
      );
    },
  );

  testWidgets(
    'setting cadence and switch save, disable choices and restore original title',
    (tester) async {
      final data = await fixture(tester);
      final store = P2Store(openRepository: data.open, now: () => now);
      await tester.runAsync(store.load);
      await tester.pumpWidget(
        MaterialApp(home: P2QuoteSettingsPage(store: store)),
      );
      expect(store.preferences.quotesEnabled, true);
      expect(store.preferences.quoteCadence, QuoteCadence.daily);
      await tester.tap(find.byKey(const Key('quote-cadence-weekly')));
      await settleStorage(tester, store);
      expect(store.preferences.quoteCadence, QuoteCadence.weekly);
      await tester.tap(find.byKey(const Key('quotes-enabled')));
      await settleStorage(tester, store);
      expect(store.preferences.quotesEnabled, false);
      expect(
        tester
            .widget<RadioListTile<QuoteCadence>>(
              find.byKey(const Key('quote-cadence-weekly')),
            )
            .enabled,
        false,
      );
      await tester.pumpWidget(const SizedBox());
      store.dispose();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpWidget(
        TimetableP2App(openRepository: data.open, now: () => now),
      );
      await waitForUi(tester, find.text('今天，心里有数'));
      expect(find.byKey(const Key('home-shiguang')), findsNothing);
    },
  );

  testWidgets(
    'narrow 320dp and 2x font show whole quote; reduced motion swaps immediately',
    (tester) async {
      final data = await fixture(tester);
      tester.view.physicalSize = const Size(320, 640);
      final store = P2Store(openRepository: data.open, now: () => now);
      await tester.runAsync(store.load);
      final longest = shiguangQuotes.reduce(
        (a, b) =>
            a.text.length + a.attribution.length >
                b.text.length + b.attribution.length
            ? a
            : b,
      );
      await tester.runAsync(
        () => store.savePreferences(
          store.preferences.copyWith(quoteId: longest.id, reduceMotion: true),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                textScaler: TextScaler.linear(2),
                disableAnimations: true,
              ),
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: AnimatedBuilder(
                    animation: store,
                    builder: (_, _) => P2QuoteHeader(store: store),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('quote-body'))).data,
        longest.text,
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('quote-source'))).data,
        '—— ${longest.attribution}',
      );
      for (final key in ['quote-body', 'quote-source']) {
        final rect = tester.getRect(find.byKey(Key(key)));
        expect(rect.left, greaterThanOrEqualTo(24));
        expect(rect.right, lessThanOrEqualTo(296));
      }
      await tester.tap(find.byKey(const Key('quote-next')));
      await settleStorage(tester, store);
      expect(
        tester.widget<Text>(find.byKey(const Key('quote-body'))).data,
        store.currentQuote!.text,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      store.dispose();
    },
  );
}
