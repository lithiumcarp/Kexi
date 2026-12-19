import 'package:flutter/material.dart';
import 'package:ruqiclass_p0/r11/settings_tab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_primary_header.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_forms.dart';
import 'package:ruqiclass_p0/p2_visual.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'current_week_test.dart' show openWeek;

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets('small title softly focuses and defocuses on reverse', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: P2PrimaryPage(
          index: 0,
          title: '今天',
          onOffset: (_) {},
          child: const Column(
            children: [
              P2PrimaryLargeTitle(child: Text('今天')),
              SizedBox(height: 1200),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final c = tester
        .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
        .controller!;
    c.jumpTo(30);
    await tester.pump();
    expect(find.byKey(const Key('p2-small-title-depth')), findsOneWidget);
    expect(
      tester
          .widget<ImageFiltered>(find.byKey(const Key('p2-small-title-depth')))
          .enabled,
      isTrue,
    );
    c.jumpTo(100);
    await tester.pump();
    expect(
      tester
          .widget<ImageFiltered>(find.byKey(const Key('p2-small-title-depth')))
          .enabled,
      isFalse,
    );
    c.jumpTo(30);
    await tester.pump();
    expect(
      tester
          .widget<ImageFiltered>(find.byKey(const Key('p2-small-title-depth')))
          .enabled,
      isTrue,
    );
    c.jumpTo(0);
    await tester.pump();
    expect(
      tester
          .widget<Opacity>(find.byKey(const Key('p2-small-title-opacity')))
          .opacity,
      0,
    );
    expect(tester.takeException(), isNull);
  });
  test('Gaussian fade has a softer shoulder and a transparent endpoint', () {
    expect(p2TopGlassStrength(20, 20, 70), 1);
    expect(p2TopGlassStrength(20.5, 20, 70), greaterThan(.9999));
    expect(p2TopGlassStrength(69.5, 20, 70), lessThan(.0001));
    expect(p2TopGlassStrength(70, 20, 70), 0);
  });
  // R11: the classic settings page is reached from the 设置 tab's last group.
  for (final module in ['my-settings', 'my-course-management']) {
    testWidgets('$module secondary heading hands off while back stays usable', (
      tester,
    ) async {
      await openWeek(
        tester,
        TeachingTerm(
          id: 't',
          firstMonday: CalendarDate(2026, 10, 5),
          totalWeeks: 20,
        ),
        now: () => DateTime(2026, 10, 7, 8),
      );
      await tester.tap(find.byKey(const Key('p2-nav-3')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(Key(module)), 200, scrollable: find.byType(Scrollable).at(1));
      await tester.tap(find.byKey(Key(module)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('p2-small-title-opacity')), findsOneWidget);
      final large = find.byKey(const Key('p2-large-title-opacity'));
      expect(tester.widget<Opacity>(large).opacity, 1);
      final before = tester.getRect(find.byKey(const Key('p2-back-control')));
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -160));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Opacity>(find.byKey(const Key('p2-small-title-opacity')))
            .opacity,
        1,
      );
      expect(tester.getRect(find.byKey(const Key('p2-back-control'))), before);
      await tester.drag(find.byType(Scrollable).last, const Offset(0, 200));
      await tester.pumpAndSettle();
      expect(tester.widget<Opacity>(large).opacity, 1);
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('p2-nav-3')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('single makeup editor also uses the secondary title handoff', (
    tester,
  ) async {
    await openWeek(
      tester,
      TeachingTerm(
        id: 't',
        firstMonday: CalendarDate(2026, 10, 5),
        totalWeeks: 20,
      ),
      now: () => DateTime(2026, 10, 7, 8),
    );
    await tester.tap(find.byKey(const Key('p2-nav-3')));
    await tester.pumpAndSettle();
    final my = tester.widget<R11SettingsContent>(find.byType(R11SettingsContent));
    Navigator.of(tester.element(find.byType(R11SettingsContent))).push<void>(
      MaterialPageRoute(builder: (_) => P2MakeupPage(store: my.store)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('p2-small-title-opacity')), findsOneWidget);
    // Target the page viewport; TextField owns additional inner Scrollables.
    final viewport = find
        .descendant(
          of: find.byType(P2MakeupPage),
          matching: find.byType(Scrollable),
        )
        .first;
    tester.state<ScrollableState>(viewport).position.jumpTo(180);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('p2-collapsed-title')), findsOneWidget);
    expect(find.text('保存单次补课'), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('p2-nav-3')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final glass in [true, false]) {
    for (final reduced in [true, false]) {
      testWidgets(
        'secondary long title narrow2x glass=$glass reduced=$reduced',
        (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          var returns = 0;
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  padding: const EdgeInsets.only(top: 24, bottom: 20),
                  textScaler: TextScaler.linear(2),
                  disableAnimations: reduced,
                ),
                child: P2EffectsScope(
                  frostedGlass: glass,
                  child: P2BrandedScaffold(
                    title: '添加课程安排',
                    onBack: () => returns++,
                    body: const P2PageList(
                      padding: EdgeInsets.fromLTRB(18, 72, 18, 36),
                      children: [
                        P2PageIntro(
                          eyebrow: '',
                          title: '添加课程安排',
                          description: '完整大标题可换行',
                        ),
                        TextField(),
                        SizedBox(height: 900),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final back = tester.getRect(find.byKey(const Key('p2-back-control')));
          final position = tester
              .state<ScrollableState>(find.byType(Scrollable).first)
              .position;
          final headingHeight = tester
              .getSize(find.byKey(const Key('p2-large-title-opacity')))
              .height;
          position.jumpTo(8 + headingHeight * .6);
          await tester.pump();
          expect(
            tester
                .widget<ImageFiltered>(
                  find.byKey(const Key('p2-small-title-depth')),
                )
                .enabled,
            glass && !reduced,
          );
          position.jumpTo(180);
          await tester.pump();
          expect(
            tester
                .widget<Opacity>(
                  find.byKey(const Key('p2-small-title-opacity')),
                )
                .opacity,
            1,
          );
          expect(
            tester
                .widget<ImageFiltered>(
                  find.byKey(const Key('p2-small-title-depth')),
                )
                .enabled,
            isFalse,
          );
          expect(
            tester.getRect(find.byKey(const Key('p2-collapsed-title'))).left,
            greaterThan(70),
          );
          expect(
            tester.getRect(find.byKey(const Key('p2-collapsed-title'))).right,
            lessThanOrEqualTo(304),
          );
          tester.view.viewInsets = const FakeViewPadding(bottom: 200);
          addTearDown(tester.view.resetViewInsets);
          await tester.pumpAndSettle();
          expect(
            tester.getRect(find.byKey(const Key('p2-back-control'))),
            back,
          );
          await tester.tap(find.byTooltip('返回'));
          await tester.pumpAndSettle();
          expect(returns, 1);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
