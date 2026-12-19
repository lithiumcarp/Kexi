import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/shiguang_quote.dart';
import 'package:ruqiclass_p0/p2_quote_header.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'current_week_test.dart' show openWeek;

class _QuoteFixture extends P2Store {
  @override
  ShiguangQuote get currentQuote => const ShiguangQuote(
    id: 'layout-fixture',
    text: '这是只用于排版测试的一句话。',
    source: '《崩坏3》· 爱莉希雅相关主线叙事与人物故事，这是一条较长的出处',
  );
  @override
  int get quoteManualRemaining => 0;
}

void main() {
  setUpAll(sqfliteFfiInit);
  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'full attribution remains readable beside exhausted quota at $scale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = _QuoteFixture();
        addTearDown(store.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: P2QuoteHeader(store: store),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final source = find.byKey(const Key('quote-source'));
        final paragraph = tester.renderObject<RenderParagraph>(source);
        expect(paragraph.didExceedMaxLines, isFalse);
        final sourceRect = tester.getRect(source);
        final buttonRect = tester.getRect(find.byKey(const Key('quote-next')));
        final bodyRect = tester.getRect(find.byKey(const Key('quote-body')));
        final labelRect = tester.getRect(find.text('拾光一语'));
        expect(sourceRect.top, greaterThanOrEqualTo(bodyRect.bottom));
        expect(sourceRect.bottom, lessThanOrEqualTo(labelRect.top));
        expect(sourceRect.bottom, lessThanOrEqualTo(buttonRect.top));
        expect(sourceRect.overlaps(buttonRect), isFalse);
        expect(sourceRect.width, closeTo(288, .1));
        expect(find.text('明日再换'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'home badge reaches right edge and week contents are centered at $scale',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await openWeek(
          tester,
          TeachingTerm(
            id: 't',
            firstMonday: CalendarDate(2026, 10, 5),
            totalWeeks: 20,
          ),
          now: () => DateTime(2026, 10, 6, 8),
        );
        final capsule = tester.getRect(
          find.byKey(const Key('p2-current-week')),
        );
        final date = tester.getRect(find.text('10/5 – 10/11'));
        expect(date.center.dx, closeTo(capsule.center.dx, .1));
        final headline = tester
            .getRect(find.text('第 1 / 20 教学周'))
            .expandToInclude(tester.getRect(find.text('本周')));
        expect(headline.center.dx, closeTo(capsule.center.dx, .1));
        final header = tester.widget<Container>(
          find.byKey(const Key('p2-day-2')),
        );
        // The header now shares the full-column material, avoiding a cut stem.
        expect(header.decoration, isNull);
        expect(find.byKey(const Key('p2-today-column-2')), findsOneWidget);
        final badge = tester.widget<Container>(
          find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.child is Text &&
                (w.child as Text).data == '6',
          ),
        );
        expect((badge.decoration as BoxDecoration).shape, BoxShape.circle);
        final rect = tester.getRect(
          find.descendant(
            of: find.byWidget(badge),
            matching: find.byType(DecoratedBox),
          ),
        );
        expect(rect.width, closeTo(rect.height, .1));
        await tester.tap(find.byKey(const Key('p2-nav-0')));
        await tester.pumpAndSettle();
        final homeRect = tester.getRect(find.byKey(const Key('p2-home-date')));
        final homeBadge = tester.getRect(
          find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.child is Text &&
                (w.child as Text).data == '第 1 教学周',
          ),
        );
        expect(homeBadge.right, closeTo(homeRect.right, .1));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
