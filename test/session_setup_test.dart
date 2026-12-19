import 'clock_wheel_driver.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_setup.dart';
import 'package:ruqiclass_p0/domain/models.dart';

Future<void> scrollEditorTo(
  WidgetTester tester,
  Finder finder,
  double delta, {
  Finder? scrollable,
}) => tester.scrollUntilVisible(
  finder,
  delta,
  scrollable: scrollable ?? find.byType(Scrollable).first,
);

void main() {
  testWidgets(
    'new afternoon period never reuses a removed original morning ID',
    (tester) async {
      tester.view.physicalSize = const Size(640, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      List<PeriodSlot>? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P2SlotEditor(
              initial: [
                PeriodSlot(
                  id: 'slot-3',
                  label: '原有早课',
                  startMinute: 480,
                  endMinute: 525,
                  order: 0,
                ),
                PeriodSlot(
                  id: 'slot-5',
                  label: '第 5 节',
                  startMinute: 840,
                  endMinute: 885,
                  order: 1,
                ),
                PeriodSlot(
                  id: 'slot-6',
                  label: '第 6 节',
                  startMinute: 900,
                  endMinute: 945,
                  order: 2,
                ),
              ],
              onConfirm: (v) async => saved = v,
            ),
          ),
        ),
      );
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('slot-slot-3')),
          matching: find.byTooltip('删除课时'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('setup-morning-count')), '0');
      await tester.enterText(
        find.byKey(const Key('setup-afternoon-count')),
        '3',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.ensureVisible(find.byKey(const Key('generate-periods')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('generate-periods')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('重新生成'));
      await tester.pumpAndSettle();
      await scrollEditorTo(
        tester,
        find.byKey(const Key('confirm-periods')),
        300,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-periods')));
      await tester.pumpAndSettle();
      expect(saved!.any((p) => p.id == 'slot-3'), false);
    },
  );
  Future<void> clock(WidgetTester tester, String name, String time) async {
    await tester.ensureVisible(find.byKey(Key('$name-button')));
    await tester.tap(find.byKey(Key('$name-button')));
    await tester.pumpAndSettle();
    await selectClockWheel(tester, name, time);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'generate two independent sessions with real lunch gap and continuous labels',
    (tester) async {
      tester.view.physicalSize = const Size(640, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      List<PeriodSlot>? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P2SlotEditor(onConfirm: (value) async => saved = value),
          ),
        ),
      );
      await clock(tester, '上午第一节开始', '08:00');
      await tester.enterText(find.byKey(const Key('setup-morning-count')), '2');
      await tester.enterText(
        find.byKey(const Key('setup-morning-lesson')),
        '40',
      );
      await tester.enterText(
        find.byKey(const Key('setup-morning-break')),
        '15',
      );
      await clock(tester, '下午第一节开始', '14:30');
      await tester.enterText(
        find.byKey(const Key('setup-afternoon-count')),
        '2',
      );
      await tester.enterText(
        find.byKey(const Key('setup-afternoon-lesson')),
        '50',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.ensureVisible(find.byKey(const Key('generate-periods')));
      await tester.tap(find.byKey(const Key('generate-periods')));
      await tester.pumpAndSettle();
      await scrollEditorTo(
        tester,
        find.byKey(const Key('confirm-periods')),
        300,
      );
      await tester.tap(find.byKey(const Key('confirm-periods')));
      await tester.pumpAndSettle();
      expect(saved!.map((p) => p.startMinute), [480, 535, 870, 930]);
      expect(saved!.map((p) => p.endMinute), [520, 575, 920, 980]);
      expect(saved!.map((p) => p.label), ['第 1 节', '第 2 节', '第 3 节', '第 4 节']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'adding morning periods retains afternoon ID and shows the updated saved label',
    (tester) async {
      tester.view.physicalSize = const Size(640, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      List<PeriodSlot>? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P2SlotEditor(
              initial: [
                PeriodSlot(
                  id: 'am',
                  label: '早课',
                  startMinute: 480,
                  endMinute: 525,
                  order: 0,
                ),
                PeriodSlot(
                  id: 'pm-linked',
                  label: '第 2 节',
                  startMinute: 840,
                  endMinute: 885,
                  order: 1,
                ),
              ],
              onConfirm: (v) async => saved = v,
            ),
          ),
        ),
      );
      await tester.enterText(find.byKey(const Key('setup-morning-count')), '2');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.ensureVisible(find.byKey(const Key('generate-periods')));
      await tester.tap(find.byKey(const Key('generate-periods')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('重新生成'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('slot-label-pm-linked'))).data,
        '第 3 节',
      );
      await scrollEditorTo(
        tester,
        find.byKey(const Key('confirm-periods')),
        300,
      );
      await tester.tap(find.byKey(const Key('confirm-periods')));
      await tester.pumpAndSettle();
      expect(saved!.last.id, 'pm-linked');
      expect(saved!.last.label, '第 3 节');
      expect(saved!.last.startMinute, 840);
      expect(saved!.first.id, 'am');
    },
  );
  testWidgets(
    'same school editor exposes separate morning and afternoon inputs',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: P2SlotEditor(onConfirm: (_) async {})),
        ),
      );
      expect(find.byKey(const Key('setup-morning-count')), findsOneWidget);
      expect(find.byKey(const Key('setup-afternoon-count')), findsOneWidget);
      expect(find.text('上午'), findsWidgets);
      expect(find.text('下午'), findsWidgets);
    },
  );
}
