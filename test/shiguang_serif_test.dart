import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_my.dart';
import 'package:ruqiclass_p0/p2_quote_header.dart';
import 'package:ruqiclass_p0/p2_store.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('the quote typeface is registered with a bundled font asset', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final manifest = jsonDecode(
      await rootBundle.loadString('FontManifest.json'),
    ) as List<dynamic>;
    final quote = manifest
        .where((entry) => entry['family'] == 'ShiguangSerif')
        .single;
    final font = (quote['fonts'] as List<dynamic>).single;
    expect(font['weight'], 500);
    expect(
      (await rootBundle.load(font['asset'] as String)).lengthInBytes,
      greaterThan(0),
    );
  });
  Future<P2Store> openStore(WidgetTester tester) async {
    final folder = Directory.systemTemp.createTempSync('shiguang_serif_');
    final store = P2Store(
      openRepository: () => SqliteScheduleRepository.open(
        path: '${folder.path}/schedule.db',
        factory: databaseFactoryFfi,
      ),
    );
    await tester.runAsync(store.load);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      store.dispose();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      folder.deleteSync(recursive: true);
    });
    return store;
  }

  testWidgets(
    'serif is scoped to quote body with coordinated size and bracketed caption',
    (tester) async {
      final store = await openStore(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: P2QuoteHeader(store: store)),
        ),
      );
      final body = tester.widget<Text>(find.byKey(const Key('quote-body')));
      final source = tester.widget<Text>(find.byKey(const Key('quote-source')));
      expect(body.style!.fontFamily, 'ShiguangSerif');
      expect(body.style!.fontSize, 22);
      expect(body.style!.fontWeight, FontWeight.w500);
      expect(source.style!.fontFamily, isNull);
      expect(source.style!.fontSize, 12);
      expect(find.text('拾光一语'), findsOneWidget);
    },
  );

  testWidgets(
    'quote switches blur only the moving content and settle clear; reduced motion removes blur',
    (tester) async {
      final store = await openStore(tester);
      var reduced = false, glass = true;
      Widget app() => MaterialApp(
        home: Scaffold(
          body: P2EffectsScope(
            frostedGlass: glass,
            child: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: AnimatedBuilder(
                animation: store,
                builder: (_, _) => P2QuoteHeader(store: store),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(app());
      await tester.runAsync(() => store.refreshQuote(manual: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final filter = find.descendant(
        of: find.byType(P2QuoteHeader),
        matching: find.byType(ImageFiltered),
      );
      expect(filter, findsOneWidget);
      expect(tester.widget<ImageFiltered>(filter).enabled, true);
      expect(find.byKey(const Key('quote-body')), findsOneWidget);
      expect(find.byKey(const Key('quote-source')), findsOneWidget);
      await tester.pumpAndSettle();
      expect(tester.widget<ImageFiltered>(filter).enabled, false);
      await tester.runAsync(() => store.refreshQuote(manual: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 35));
      reduced = true;
      await tester.pumpWidget(app());
      await tester.pump();
      expect(tester.widget<ImageFiltered>(filter).enabled, false);
      expect(
        tester.widget<Text>(find.byKey(const Key('quote-body'))).data,
        store.currentQuote!.text,
      );
      glass = false;
      await tester.pumpWidget(app());
      expect(filter, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('quote settings no longer contain the corpus footnote', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = await openStore(tester);
    await tester.pumpWidget(
      MaterialApp(home: P2QuoteSettingsPage(store: store)),
    );
    expect(find.textContaining('165 句诗文'), findsNothing);
  });
}
