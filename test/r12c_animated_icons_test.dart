import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/r12/animated_icons.dart';

Widget _host(Widget child, {bool reduce = false}) => MediaQuery(
      data: MediaQueryData(disableAnimations: reduce),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: child),
      ),
    );

Widget _all({required bool on}) => Wrap(
      children: [
        R12AnimatedCheck(play: on, size: 32, color: Colors.green),
        R12PulseDot(active: on, color: Colors.red),
        R12BellRing(active: on, color: Colors.blue),
        R12SparkleIcon(active: on, color: Colors.purple),
        R12ThemeToggleIcon(active: on, color: Colors.orange),
        R12StepBadge(step: 2, done: on, color: Colors.teal),
      ],
    );

double _numberOpacity(WidgetTester tester, String text) => tester
    .widget<Opacity>(
      find.ancestor(of: find.text(text), matching: find.byType(Opacity)).first,
    )
    .opacity;

void main() {
  testWidgets('all icons build, toggle and animate without errors',
      (tester) async {
    await tester.pumpWidget(_host(_all(on: false)));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_host(_all(on: true)));
    // Mid-flight frames (repeating pulse/sparkle never settle, so pump fixed).
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(tester.takeException(), isNull);
    expect(tester.binding.hasScheduledFrame, isTrue); // loops are running
    await tester.pumpWidget(_host(_all(on: false)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('step badge morphs number into check with spring',
      (tester) async {
    await tester.pumpWidget(_host(const R12StepBadge(step: 3)));
    expect(_numberOpacity(tester, '3'), 1);
    await tester.pumpWidget(_host(const R12StepBadge(step: 3, done: true)));
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpAndSettle();
    expect(_numberOpacity(tester, '3'), 0);
    expect(find.bySemanticsLabel('第 3 步，已完成'), findsOneWidget);
  });

  testWidgets('disableAnimations shows end state immediately, no tickers',
      (tester) async {
    await tester.pumpWidget(_host(_all(on: false), reduce: true));
    await tester.pumpWidget(_host(_all(on: true), reduce: true));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(_numberOpacity(tester, '2'), 0);
    expect(tester.takeException(), isNull);
  });
}
