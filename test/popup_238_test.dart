import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_liquid_glass.dart';
import 'package:ruqiclass_p0/p2_popup.dart';

void main() {
  testWidgets('weekday popup opens with a complete first option', (t) async {
    t.view.physicalSize = const Size(375, 667);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: P2DropdownField<int>(
              initialValue: 3,
              decoration: const InputDecoration(labelText: '星期'),
              items: [
                for (var i = 1; i <= 7; i++)
                  DropdownMenuItem(value: i, child: Text('周$i')),
              ],
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('周3').first);
    await t.pumpAndSettle();
    final panel = t.getRect(find.byType(P2LiquidGlass));
    final first = t.getRect(find.widgetWithText(ListTile, '周1'));
    expect(first.top, greaterThanOrEqualTo(panel.top));
    expect(first.bottom, lessThanOrEqualTo(panel.bottom));
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'long dropdown starts on selection and closes on back or outside',
    (t) async {
      int? selected;
      t.view.physicalSize = const Size(375, 667);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: P2DropdownField<int>(
                  key: const Key('field'),
                  initialValue: 48,
                  decoration: const InputDecoration(labelText: '选择课时'),
                  items: [
                    for (var i = 0; i < 60; i++)
                      DropdownMenuItem(value: i, child: Text('第 $i 课时')),
                  ],
                  onChanged: (value) => selected = value,
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.byKey(const Key('field')));
      await t.pumpAndSettle();
      final selection = find.widgetWithText(ListTile, '第 48 课时');
      expect(selection.hitTestable(), findsOneWidget);
      final panel = t.getRect(find.byType(P2LiquidGlass));
      expect(panel.height, lessThanOrEqualTo(380));
      expect(panel.left, greaterThanOrEqualTo(16));
      expect(panel.right, lessThanOrEqualTo(359));
      await t.tap(selection);
      await t.pumpAndSettle();
      expect(selected, 48);
      expect(find.byType(P2LiquidGlass), findsNothing);
      await t.tap(find.byKey(const Key('field')));
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(P2LiquidGlass), findsNothing);
      await t.tap(find.byKey(const Key('field')));
      await t.pumpAndSettle();
      await t.tapAt(const Offset(4, 4));
      await t.pumpAndSettle();
      expect(find.byType(P2LiquidGlass), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'popup honors opaque preference, keyboard bounds and large text',
    (t) async {
      t.view.physicalSize = const Size(667, 375);
      t.view.devicePixelRatio = 1;
      t.view.viewInsets = const FakeViewPadding(bottom: 140);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetViewInsets);
      await t.pumpWidget(
        P2EffectsScope(
          frostedGlass: false,
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showP2AnchoredPopup<void>(
                    context: context,
                    anchor: const Rect.fromLTWH(610, 330, 40, 40),
                    label: '测试小窗',
                    builder: (context) => SingleChildScrollView(
                      child: Column(
                        children: [
                          for (var i = 0; i < 30; i++)
                            ListTile(title: Text('选项 $i')),
                        ],
                      ),
                    ),
                  ),
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('打开'));
      await t.pumpAndSettle();
      final panel = t.getRect(find.byType(P2LiquidGlass));
      expect(panel.top, greaterThanOrEqualTo(12));
      expect(panel.bottom, lessThanOrEqualTo(223));
      expect(find.byType(BackdropFilter), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}
