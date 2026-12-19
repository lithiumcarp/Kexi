import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_visual.dart';

void main() {
  Widget page({bool reduced = false, bool dark = false, double scale = 1}) =>
      MaterialApp(
        theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
        home: MediaQuery(
          data: MediaQueryData(
            padding: const EdgeInsets.only(top: 24, bottom: 20),
            disableAnimations: reduced,
            textScaler: TextScaler.linear(scale),
          ),
          child: P2BrandedScaffold(
            body: ListView(
              key: const Key('test-top-scroll'),
              padding: const EdgeInsets.fromLTRB(18, 75, 18, 36),
              children: List.generate(
                24,
                (i) => SizedBox(height: 70, child: Text('合成内容 $i')),
              ),
            ),
          ),
        ),
      );

  testWidgets(
    'content scrolls under the fixed header with initial inset intact',
    (tester) async {
      await tester.pumpWidget(page(reduced: true));
      await tester.pumpAndSettle();
      final scroll = find.byKey(const Key('test-top-scroll'));
      final header = find.byKey(const Key('p2-top-blur'));
      expect(find.byKey(const Key('p2-brand-header')), findsNothing);
      final headerBefore = tester.getRect(header);
      expect(tester.getRect(scroll).top, 24);
      expect(tester.getRect(find.text('合成内容 0')).top, 99);
      expect(find.byKey(const Key('p2-top-blur')), findsOneWidget);
      await tester.drag(scroll, const Offset(0, -210));
      await tester.pumpAndSettle();
      expect(tester.getRect(header), headerBefore);
      expect(
        tester.getRect(find.text('合成内容 2')).top,
        lessThan(headerBefore.bottom + 45),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'top blur stays clipped and does not expose decorative semantics',
    (tester) async {
      await tester.pumpWidget(page(reduced: true));
      await tester.pumpAndSettle();
      final effect = find.byKey(const Key('p2-top-blur'));
      expect(effect, findsOneWidget);
      expect(tester.getRect(effect).height, lessThan(125));
      expect(
        find.descendant(of: effect, matching: find.byType(BackdropFilter)),
        findsWidgets,
      );
      expect(
        find.ancestor(of: effect, matching: find.byType(IgnorePointer)),
        findsWidgets,
      );
      expect(
        find.ancestor(of: effect, matching: find.byType(ExcludeSemantics)),
        findsWidgets,
      );
      expect(
        find.descendant(of: effect, matching: find.byType(Opacity)),
        findsNothing,
      );
    },
  );

  testWidgets('dark large text and reduced motion preserve header position', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(page(reduced: true, dark: true, scale: 1.5));
    await tester.pumpAndSettle();
    final header = find.byKey(const Key('p2-top-blur'));
    final before = tester.getRect(header);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getRect(header), before);
    expect(tester.takeException(), isNull);
  });
}
