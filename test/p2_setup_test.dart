import 'clock_wheel_driver.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_setup.dart';

void main() {
  testWidgets('regeneration warns before replacing previously saved periods', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: P2SlotEditor(
            initial: [
              PeriodSlot(
                id: 'saved',
                label: '已手调时段',
                startMinute: 700,
                endMinute: 745,
                order: 0,
              ),
            ],
            onConfirm: (_) async {},
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('上午第一节开始-button')));
    await tester.pumpAndSettle();
    await selectClockWheel(tester, '上午第一节开始', '08:00');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('setup-morning-count')), '2');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('generate-periods')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('generate-periods')));
    await tester.pumpAndSettle();

    expect(find.text('重新生成会替换当前预览'), findsOneWidget);
    await tester.tap(find.text('保留修改'));
    await tester.pumpAndSettle();
    expect(find.text('第 1 节'), findsOneWidget);
    expect(find.byKey(const Key('slot-saved')), findsOneWidget);
  });
}
