import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/semantics.dart';
import 'package:ruqiclass_p0/p2_primary_header.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'current_week_test.dart' show openWeek;

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets('primary titles hand off on scroll and restore on reverse', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 20);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    await openWeek(
      tester,
      TeachingTerm(
        id: 't',
        firstMonday: CalendarDate(2026, 10, 5),
        totalWeeks: 20,
      ),
      now: () => DateTime(2026, 10, 7, 8),
    );
    for (final (index, title) in [(0, '接下来'), (1, '周课表'), (2, '课表集'), (3, '设置')]) {
      await tester.tap(find.byKey(Key('p2-nav-$index')));
      await tester.pumpAndSettle();
      final scroll = find.byKey(PageStorageKey<int>(index));
      expect(find.byKey(const Key('p2-small-title-opacity')), findsOneWidget);
      final scroller = tester.widget<SingleChildScrollView>(scroll);
      final controller = scroller.controller!;
      controller.jumpTo(0);
      await tester.pump();
      final large = find.byKey(const Key('p2-large-title-opacity'));
      final small = find.byKey(const Key('p2-small-title-opacity'));
      expect(tester.widget<Opacity>(large).opacity, 1);
      expect(tester.widget<Opacity>(small).opacity, 0);
      expect(
        tester
            .getRect(find.descendant(of: large, matching: find.text(title)))
            .top,
        40,
      );
      final initialBottom = tester
          .getRect(find.byKey(const Key('p2-top-blur')))
          .bottom;
      controller.jumpTo(30);
      await tester.pump();
      expect(tester.widget<Opacity>(large).opacity, inExclusiveRange(0, 1));
      expect(tester.widget<Opacity>(small).opacity, inExclusiveRange(0, 1));
      controller.jumpTo(
        100.clamp(0, controller.position.maxScrollExtent).toDouble(),
      );
      await tester.pump();
      expect(tester.widget<Opacity>(large).opacity, 0);
      expect(tester.widget<Opacity>(small).opacity, 1);
      expect(
        find.descendant(of: small, matching: find.text(title)),
        findsOneWidget,
      );
      expect(
        tester.getRect(find.byKey(const Key('p2-top-blur'))).bottom,
        greaterThan(initialBottom),
      );
      controller.jumpTo(0);
      await tester.pump();
      expect(tester.widget<Opacity>(large).opacity, 1);
      expect(tester.widget<Opacity>(small).opacity, 0);
      expect(
        tester.getRect(find.byKey(const Key('p2-top-blur'))).bottom,
        initialBottom,
      );
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.byKey(const Key('p2-nav-1')));
    await tester.pumpAndSettle();
    final weekController = tester
        .widget<SingleChildScrollView>(find.byKey(const PageStorageKey<int>(1)))
        .controller!;
    final savedOffset = 100
        .clamp(0, weekController.position.maxScrollExtent)
        .toDouble();
    weekController.jumpTo(savedOffset);
    await tester.pump();
    await tester.tap(find.byKey(const Key('p2-nav-0')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Opacity>(find.byKey(const Key('p2-small-title-opacity')))
          .opacity,
      0,
    );
    await tester.tap(find.byKey(const Key('p2-nav-1')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SingleChildScrollView>(
            find.byKey(const PageStorageKey<int>(1)),
          )
          .controller!
          .offset,
      savedOffset,
    );
    expect(
      tester
          .widget<Opacity>(find.byKey(const Key('p2-small-title-opacity')))
          .opacity,
      1,
    );
    await tester.tap(find.byKey(const Key('p2-nav-0')));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(find.byKey(const Key('p2-nav-2')));
    await tester.pumpAndSettle();
    expect(find.byType(P2PrimaryPage), findsOneWidget);
    expect(find.byKey(const PageStorageKey<int>(2)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  Future<void> openShortPage(
    WidgetTester tester, {
    bool glass = true,
    bool reduced = false,
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            padding: const EdgeInsets.only(top: 44, bottom: 24),
            disableAnimations: reduced,
            textScaler: TextScaler.linear(scale),
          ),
          child: P2EffectsScope(
            frostedGlass: glass,
            child: P2PrimaryPage(
              index: 0,
              title: '今天',
              onOffset: (_) {},
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  P2PrimaryLargeTitle(
                    child: Text(
                      '今天',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  SizedBox(height: 30),
                  Text('短页面正文'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final glass in [true, false]) {
    for (final reduced in [true, false]) {
      testWidgets(
        'narrow large-text short page glass=$glass reduced=$reduced',
        (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await openShortPage(tester, glass: glass, reduced: reduced, scale: 2);
          final c = tester
              .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
              .controller!;
          expect(c.position.maxScrollExtent, greaterThan(70));
          c.jumpTo(30);
          await tester.pump();
          final filter = tester.widget<ImageFiltered>(
            find.byKey(const Key('p2-large-title-depth')),
          );
          expect(filter.enabled, glass && !reduced);
          c.jumpTo(c.position.maxScrollExtent);
          await tester.pump();
          expect(
            tester
                .widget<Opacity>(
                  find.byKey(const Key('p2-small-title-opacity')),
                )
                .opacity,
            1,
          );
          final title = tester.getRect(
            find.byKey(const Key('p2-collapsed-title')),
          );
          expect(title.top, greaterThanOrEqualTo(44));
          expect(title.right, lessThanOrEqualTo(304));
          if (!glass) {
            expect(
              tester.getRect(find.byKey(const Key('p2-top-opaque'))).bottom,
              lessThanOrEqualTo(title.bottom + 6.1),
            );
          }
          expect(
            find.byKey(const Key('p2-top-opaque')),
            glass ? findsNothing : findsOneWidget,
          );
          c.jumpTo(0);
          await tester.pump();
          expect(
            tester
                .widget<Opacity>(
                  find.byKey(const Key('p2-large-title-opacity')),
                )
                .opacity,
            1,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('one accessible title remains through partial handoff', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await openShortPage(tester);
    final c = tester
        .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
        .controller!;
    for (final offset in [0.0, 24.0, 28.0, 40.0, c.position.maxScrollExtent]) {
      c.jumpTo(offset);
      await tester.pump();
      var count = 0;
      void visit(SemanticsNode node) {
        count += node.label.split('\n').where((label) => label == '今天').length;
        node.visitChildren((child) {
          visit(child);
          return true;
        });
      }

      visit(
        tester
            .binding
            .renderViews
            .first
            .owner!
            .semanticsOwner!
            .rootSemanticsNode!,
      );
      expect(count, 1, reason: 'scroll offset $offset must retain one title');
    }
    handle.dispose();
  });
}
