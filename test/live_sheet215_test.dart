import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_form_sheet.dart';

void main() {
  testWidgets('sheet blur follows height and background remains live', (
    tester,
  ) async {
    final controller = P2FormSheetController();
    final text = ValueNotifier('旧背景');
    addTearDown(controller.dispose);
    addTearDown(text.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            P2EffectsScope(frostedGlass: true, child: child!),
        home: Builder(
          builder: (context) => P2FormSheetHost(
            controller: controller,
            child: Scaffold(
              body: Column(
                children: [
                  ValueListenableBuilder(
                    valueListenable: text,
                    builder: (_, value, _) => Text(value),
                  ),
                  TextButton(
                    onPressed: () => showP2FormSheet<void>(
                      context: context,
                      background: controller,
                      label: '测试',
                      builder: (context) => Scaffold(
                        body: TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('关闭测试'),
                        ),
                      ),
                    ),
                    child: const Text('打开测试'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开测试'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final blur = find.byKey(const Key('p2-form-background-live-blur'));
    expect(tester.widget<ImageFiltered>(blur).enabled, isTrue);
    expect(controller.progress, greaterThan(0));
    expect(controller.progress, lessThan(1));
    text.value = '实时新背景';
    await tester.pump();
    expect(find.text('实时新背景'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(controller.progress, 1);
    await tester.tap(find.text('关闭测试'));
    await tester.pumpAndSettle();
    expect(tester.widget<ImageFiltered>(blur).enabled, isFalse);
    expect(controller.isActive, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
