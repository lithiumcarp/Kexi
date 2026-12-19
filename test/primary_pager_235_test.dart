import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_primary_pager.dart';

void main() {
  late ValueNotifier<double> progress;
  late GlobalKey<P2PrimaryPagerState> pager;
  late List<int> selections;
  Future<void> start(WidgetTester t, {bool reduced = false}) async {
    progress = ValueNotifier(0);
    pager = GlobalKey<P2PrimaryPagerState>();
    selections = [];
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                height: 620,
                child: P2PrimaryPager(
                  key: pager,
                  progress: progress,
                  onSettled: selections.add,
                  itemBuilder: (context, index) => ListView(
                    key: PageStorageKey('vertical-$index'),
                    children: [
                      Text('page-$index', key: ValueKey('heading-$index')),
                      for (var i = 0; i < 40; i++)
                        SizedBox(height: 50, child: Text('row-$index-$i')),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  tearDown(() => progress.dispose());
  testWidgets('drag follows finger, quarter travel commits only on settle', (
    t,
  ) async {
    await start(t);
    final origin = t.getTopLeft(find.byKey(const ValueKey('heading-0')));
    final g = await t.startGesture(t.getCenter(find.byType(P2PrimaryPager)));
    await g.moveBy(const Offset(-20, 0));
    await t.pump();
    await g.moveBy(const Offset(-120, 0));
    await t.pump();
    expect(progress.value, greaterThan(.25));
    expect(
      t.getTopLeft(find.byKey(const ValueKey('heading-0'))).dx,
      lessThan(origin.dx - 80),
    );
    expect(selections, isEmpty);
    await t.pump(const Duration(milliseconds: 200));
    await g.up();
    await t.pumpAndSettle();
    expect(progress.value, closeTo(1, .001));
    expect(selections, [1]);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'short slow drag returns; vertical scrolling does not change page',
    (t) async {
      await start(t);
      final g = await t.startGesture(t.getCenter(find.byType(P2PrimaryPager)));
      await g.moveBy(const Offset(-55, 0));
      await t.pump(const Duration(milliseconds: 300));
      await g.up();
      await t.pumpAndSettle();
      expect(progress.value, closeTo(0, .001));
      expect(selections, isEmpty);
      final y = t.getTopLeft(find.text('row-0-5')).dy;
      await t.drag(find.byType(P2PrimaryPager), const Offset(0, -220));
      await t.pumpAndSettle();
      expect(progress.value, closeTo(0, .001));
      expect(t.getTopLeft(find.text('row-0-5')).dy, lessThan(y - 150));
    },
  );
  testWidgets(
    'direct first to last selection never settles on intermediate page',
    (t) async {
      await start(t);
      pager.currentState!.goTo(2);
      await t.pumpAndSettle();
      expect(progress.value, closeTo(2, .001));
      expect(selections, [2]);
    },
  );
  testWidgets(
    'tap and vertical drag interrupt drive safely without stale selection',
    (t) async {
      await start(t);
      pager.currentState!.goTo(2);
      await t.pump();
      await t.pump(const Duration(milliseconds: 65));
      expect(progress.value, inExclusiveRange(0, 2));
      await t.tap(find.byType(P2PrimaryPager));
      await t.pumpAndSettle();
      expect(progress.value, closeTo(2, .001));
      expect(selections.last, 2);
      pager.currentState!.goTo(0);
      await t.pump();
      await t.pump(const Duration(milliseconds: 65));
      expect(progress.value, inExclusiveRange(0, 2));
      await t.drag(find.byType(P2PrimaryPager), const Offset(0, -90));
      await t.pumpAndSettle();
      expect(progress.value, closeTo(0, .001));
      expect(selections.last, 0);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'cancelled pointer and end boundary settle without residual motion',
    (t) async {
      await start(t);
      final g = await t.startGesture(t.getCenter(find.byType(P2PrimaryPager)));
      await g.moveBy(const Offset(30, 0));
      await t.pump();
      await g.moveBy(const Offset(110, 0));
      await t.pump();
      await g.cancel();
      await t.pumpAndSettle();
      expect(progress.value, closeTo(0, .001));
      expect(selections, isEmpty);
      expect(t.binding.transientCallbackCount, 0);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'rapid reversing targets and retained vertical positions are safe',
    (t) async {
      await start(t);
      await t.drag(find.byType(P2PrimaryPager), const Offset(0, -230));
      await t.pumpAndSettle();
      final y = t.getTopLeft(find.text('row-0-5')).dy;
      pager.currentState!.goTo(2);
      await t.pump(const Duration(milliseconds: 80));
      pager.currentState!.goTo(0);
      await t.pumpAndSettle();
      expect(progress.value, closeTo(0, .001));
      expect(t.getTopLeft(find.text('row-0-5')).dy, closeTo(y, 1));
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'fast short flick changes page; reduced mode tap reaches target',
    (t) async {
      await start(t);
      await t.fling(find.byType(P2PrimaryPager), const Offset(-90, 0), 1000);
      await t.pumpAndSettle();
      expect(progress.value, closeTo(1, .001));
      await start(t, reduced: true);
      pager.currentState!.goTo(2);
      await t.pumpAndSettle();
      expect(progress.value, closeTo(2, .001));
    },
  );
}
