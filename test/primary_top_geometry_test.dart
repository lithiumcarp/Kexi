import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_top_blur.dart';
import 'package:ruqiclass_p0/p2_visual.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'current_week_test.dart' show openWeek;

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets(
    'primary fade uses available top background without a brand spacer',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(padding: EdgeInsets.only(top: 24)),
            child: const Align(
              alignment: Alignment.topCenter,
              child: P2FrostedBrandHeader(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final bounds = tester.getRect(find.byKey(const Key('p2-top-blur')));
      final backdrop = tester.widget<P2ProgressiveTopBackdrop>(
        find.byType(P2ProgressiveTopBackdrop),
      );
      expect(bounds.top, 0);
      expect(bounds.height, 40); // Safe area24 + compact content inset16.
      expect(backdrop.fullBlurEnd, 0);
      expect(bounds.bottom - backdrop.fullBlurEnd, 40);
      expect(find.byKey(const Key('p2-brand-header')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'all three primary titles start below the fade and share its bounds',
    (tester) async {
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
        now: () => DateTime(2026, 10, 6, 8),
      );
      for (final (index, title) in [(1, '周课表'), (0, '接下来'), (2, '课表集'), (3, '设置')]) {
        await tester.tap(find.byKey(Key('p2-nav-$index')));
        await tester.pumpAndSettle();
        final top = tester.getRect(find.byKey(const Key('p2-top-blur')));
        final headline = find.descendant(
          of: find.byKey(PageStorageKey<int>(index)),
          matching: find.text(title),
        );
        expect(tester.getRect(headline).top, closeTo(40, .1));
        expect(tester.getRect(headline).top, greaterThanOrEqualTo(top.bottom));
        expect(top.height, 40);
        expect(top.left, 0);
        expect(top.right, 390);
        expect(tester.takeException(), isNull);
      }
    },
  );
  testWidgets('secondary back bar keeps the accepted geometry', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(padding: EdgeInsets.only(top: 24)),
          child: Align(
            alignment: Alignment.topCenter,
            child: P2FrostedBrandHeader(onBack: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byKey(const Key('p2-top-blur')));
    expect(rect.height, 88);
    expect(
      tester
          .widget<P2ProgressiveTopBackdrop>(
            find.byType(P2ProgressiveTopBackdrop),
          )
          .fullBlurEnd,
      64,
    );
    expect(find.byKey(const Key('p2-back-control')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
