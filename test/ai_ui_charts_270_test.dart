import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_ui_charts.dart';
import 'package:ruqiclass_p0/ai/ai_ui_protocol.dart';

AiUiNode chart(String type, List<num> values, {bool longLabels = false}) =>
    AiUiNode(type, '已知数据', '仅用于测试', {
      'unit': '分钟',
      'items': [
        for (var i = 0; i < values.length; i++)
          {
            'label': longLabels ? '第${i + 1}项完整课程名称与学习时间' : '项目${i + 1}',
            'value': values[i],
          },
      ],
    }, 'stable-$type');

Future<void> mount(
  WidgetTester tester,
  AiUiNode node, {
  double scale = 1,
  Brightness brightness = Brightness.light,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: AiUiChart(node: node),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'vertical drag over a plot scrolls the chat instead of selecting',
    (tester) async {
      tester.view.physicalSize = const Size(320, 500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await mount(tester, chart('line', [10, 20, 30, 40, 20, 30, 40, 50]));
      final state = tester.state<ScrollableState>(find.byType(Scrollable));
      await tester.dragFrom(
        tester.getCenter(find.byKey(const ValueKey('ai-line-plot'))),
        const Offset(0, -140),
      );
      await tester.pumpAndSettle();
      expect(state.position.pixels, greaterThan(50));
      expect(find.textContaining('已选择：'), findsNothing);
    },
  );
  testWidgets('plot taps select data without installing drag gestures', (
    tester,
  ) async {
    await mount(tester, chart('line', [10, 20]));
    final plot = find.byKey(const ValueKey('ai-line-plot'));
    await tester.tapAt(tester.getTopRight(plot) + const Offset(-10, 20));
    await tester.pumpAndSettle();
    expect(find.text('已选择：项目2 · 20 分钟'), findsOneWidget);
    await mount(tester, chart('donut', [10, 10]));
    final ring = find.byKey(const ValueKey('ai-donut-plot'));
    await tester.tapAt(tester.getCenter(ring) + const Offset(65, 0));
    await tester.pumpAndSettle();
    expect(find.text('已选择：项目1 · 10 分钟'), findsOneWidget);
  });
  for (final type in ['bars', 'line', 'donut']) {
    testWidgets(
      '$type selects exact value locally and preserves it on rebuild',
      (tester) async {
        final node = chart(type, [12.5, 31.25]);
        await mount(tester, node);
        await tester.tap(find.byKey(const ValueKey('chart-item-1')));
        await tester.pumpAndSettle();
        expect(find.text('已选择：项目2 · 31.25 分钟'), findsOneWidget);
        await mount(tester, chart(type, [12.5, 31.25]));
        expect(find.text('已选择：项目2 · 31.25 分钟'), findsOneWidget);
        expect(tester.binding.hasScheduledFrame, isFalse);
      },
    );
  }

  testWidgets(
    'zero donut states total without percentages or division errors',
    (tester) async {
      await mount(tester, chart('donut', [0, 0, 0]));
      expect(find.text('暂无占比，所有数值均为 0'), findsOneWidget);
      expect(find.text('合计：0 分钟'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('chart-item-2')));
      await tester.pumpAndSettle();
      expect(find.text('已选择：项目3 · 0 分钟'), findsOneWidget);
    },
  );

  testWidgets(
    'negative and extreme line data paints readable axes and remains selectable',
    (tester) async {
      await mount(tester, chart('line', [-1000000000, 0, 1000000000]));
      expect(find.text('-10亿'), findsOneWidget);
      expect(find.text('10亿'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('chart-item-0')));
      await tester.pumpAndSettle();
      expect(find.text('已选择：项目1 · -1000000000 分钟'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'chart item supports keyboard and exposes selected button semantics',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await mount(tester, chart('bars', [0, 10]));
      final button = find.byKey(const ValueKey('chart-item-0'));
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(button).width, greaterThanOrEqualTo(44));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('已选择：项目1 · 0 分钟'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(const ValueKey('chart-semantics-0'))),
        matchesSemantics(
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          isFocusable: true,
          isFocused: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
          hasFocusAction: true,
          label: '项目1，0 分钟',
        ),
      );
      semantics.dispose();
    },
  );

  testWidgets(
    '320dp and double text stays in outer scroll and settles in both themes',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final brightness in Brightness.values) {
        for (final type in ['bars', 'line', 'donut']) {
          await mount(
            tester,
            chart(type, [0, 1, 2, 3, 4, 5, 6, 1000000000], longLabels: true),
            scale: 2,
            brightness: brightness,
          );
          expect(tester.takeException(), isNull, reason: '$type $brightness');
          expect(find.byType(Scrollable), findsOneWidget);
          expect(tester.binding.hasScheduledFrame, isFalse);
          expect(find.byKey(const ValueKey('chart-item-7')), findsOneWidget);
        }
      }
    },
  );
}
