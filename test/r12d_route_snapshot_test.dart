// R12d: a page route moves as one texture in BOTH directions (the pop used to
// draw the shell live with every blur under a moving transform: 退出卡顿).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_motion.dart';
import 'package:ruqiclass_p0/p2_visual.dart';

void main() {
  testWidgets('push and pop both snapshot; idle pages stay live', (t) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        theme: ThemeData(
          pageTransitionsTheme: const PageTransitionsTheme(
            builders: {
              TargetPlatform.android: P2PageTransitions(),
              TargetPlatform.iOS: P2PageTransitions(),
            },
          ),
        ),
        home: const Scaffold(body: Text('shell')),
      ),
    );
    bool snapshotting() => t
        .widgetList<SnapshotWidget>(
          find.byType(SnapshotWidget, skipOffstage: false),
        )
        .any((w) => w.controller.allowSnapshotting);

    expect(snapshotting(), false);
    nav.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: P2PageIntro(title: 'child')),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 8));
    final title = find.text('child');
    expect(
      t
          .widgetList<Opacity>(
            find.ancestor(of: title, matching: find.byType(Opacity)),
          )
          .where((widget) => widget.opacity < .999),
      isEmpty,
      reason: 'the first snapshot already contains a fully visible title',
    );
    await t.pump(const Duration(milliseconds: 100));
    expect(snapshotting(), true, reason: 'push');
    await t.pumpAndSettle();
    expect(snapshotting(), false, reason: 'idle after push');

    nav.currentState!.pop();
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    expect(snapshotting(), true, reason: 'pop');
    expect(
      t
          .widgetList<SnapshotWidget>(
            find.byType(SnapshotWidget, skipOffstage: false),
          )
          .where((widget) => widget.controller.allowSnapshotting),
      hasLength(1),
      reason: 'only the moving route needs a texture on pop',
    );
    expect(
      find.byType(FadeTransition).evaluate().where((e) {
        final w = e.widget as FadeTransition;
        return w.opacity.value < .999;
      }),
      isEmpty,
      reason: 'no whole-page fade on pop',
    );
    await t.pump(const Duration(milliseconds: 200));
    final width = t.getSize(find.byType(Scaffold).last).width;
    expect(
      t.getTopLeft(title).dx,
      greaterThan(width * .8),
      reason: 'the outgoing route clears the viewport before removal',
    );
    await t.pumpAndSettle();
    expect(snapshotting(), false);
    expect(find.text('shell'), findsOneWidget);
  });
}
