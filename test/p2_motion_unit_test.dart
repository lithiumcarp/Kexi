import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_motion.dart';
import 'package:ruqiclass_p0/p2_inputs.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';

void main() {
  testWidgets(
    'a previously saved card stops glowing when feedback targets another card',
    (tester) async {
      var sequence = 1;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (_, setState) {
              update = setState;
              return Center(
                child: P2SavePulse(
                  sequence: sequence,
                  child: const SizedBox(
                    width: 120,
                    height: 80,
                    child: Text('课程'),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      update(() => sequence = 0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: find.byType(P2SavePulse),
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      expect((decoration.border! as Border).top.color.a, 0);
    },
  );

  testWidgets(
    'date month changes keep one consistent calendar and latest month',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P2DateField(
              label: '日期',
              value: CalendarDate(2026, 10, 1),
              onChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('日期-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('下个月'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const Key('date-2026-10-01')), findsOneWidget);
      expect(find.byKey(const Key('date-2026-11-01')), findsNothing);
      await tester.tap(find.byTooltip('下个月'));
      await tester.pumpAndSettle();
      expect(find.text('2026 年 12 月'), findsOneWidget);
      expect(find.byKey(const Key('date-2026-12-01')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'date and clock panels fit narrow large text with bottom safe area',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              textScaler: TextScaler.linear(1.5),
              padding: EdgeInsets.only(bottom: 32),
            ),
            child: Scaffold(
              body: SafeArea(
                child: ListView(
                  children: [
                    P2DateField(
                      label: '校历日期',
                      value: CalendarDate(2026, 10, 1),
                      onChanged: (_) {},
                    ),
                    P2ClockField(label: '第一节开始', value: 480, onChanged: (_) {}),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('校历日期-button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('第一节开始-button')));
      await tester.tap(find.byKey(const Key('第一节开始-button')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'retargeting an entering page preserves its current opacity and position',
    (tester) async {
      var page = 'A';
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return P2ContentTransition(identity: page, child: Text(page));
            },
          ),
        ),
      );
      update(() => page = 'B');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      final opacity = find
          .ancestor(of: find.text('B'), matching: find.byType(Opacity))
          .first;
      final transform = find
          .ancestor(of: find.text('B'), matching: find.byType(Transform))
          .first;
      final beforeOpacity = tester.widget<Opacity>(opacity).opacity;
      final beforeX = tester.widget<Transform>(transform).transform.storage[12];
      update(() => page = 'C');
      await tester.pump();
      expect(
        tester.widget<Opacity>(opacity).opacity,
        closeTo(beforeOpacity, 0.00001),
      );
      expect(
        tester.widget<Transform>(transform).transform.storage[12],
        closeTo(beforeX, 0.00001),
      );
      await tester.pumpAndSettle();
      expect(find.text('C'), findsOneWidget);
      expect(find.text('A'), findsNothing);
      expect(find.text('B'), findsNothing);
    },
  );

  testWidgets(
    'frosted dialog consumes backdrop taps and leaves no filter after back',
    (tester) async {
      var pressed = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () {
                    pressed++;
                    showP2Dialog<void>(
                      context: context,
                      builder: (_) => const AlertDialog(
                        title: Text('确认合成操作'),
                        content: Text('测试弹层'),
                      ),
                    );
                  },
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('p2-dialog-blur')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('p2-dialog-blur')), findsNothing);
      expect(pressed, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced motion replaces content immediately without retaining outgoing page',
    (tester) async {
      var page = 'A';
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: StatefulBuilder(
              builder: (_, setState) {
                update = setState;
                return P2ContentTransition(identity: page, child: Text(page));
              },
            ),
          ),
        ),
      );
      update(() => page = 'B');
      await tester.pump();
      expect(find.text('A'), findsNothing);
      expect(find.text('B'), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    },
  );
}
