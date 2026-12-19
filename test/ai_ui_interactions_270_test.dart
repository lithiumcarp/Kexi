import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_ui_interactions.dart';
import 'package:ruqiclass_p0/ai/ai_ui_protocol.dart';
import 'package:ruqiclass_p0/p2_palette.dart';

AiUiNode _node(
  String type,
  Map<String, dynamic> data, [
  String signature = 'a',
]) => AiUiNode(type, '建议', '仅供参考', data, signature);

const _checks = {
  'items': [
    {'label': '复习概念', 'detail': '对照笔记检查理解'},
    {'label': '完成练习'},
  ],
};
const _tabs = {
  'items': [
    {'label': '今天', 'body': '**先复习**基础概念'},
    {'label': '明天', 'body': '再完成`练习`'},
  ],
};

Widget _host(
  AiUiNode node, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool reduceMotion = false,
  String tail = '',
}) {
  final palette = P2Palette(
    seed: const Color(p2DefaultSeed),
    brightness: brightness,
  );
  return MaterialApp(
    theme: ThemeData(colorScheme: palette.scheme, extensions: [palette]),
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(320, 1000),
        textScaler: TextScaler.linear(scale),
        disableAnimations: reduceMotion,
      ),
      child: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AiUiInteraction(node: node),
              Text(tail),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'checklist toggles locally and retains checks on same signature',
    (tester) async {
      await tester.pumpWidget(_host(_node('checklist', _checks)));
      expect(find.text('0 / 2'), findsOneWidget);
      await tester.tap(find.text('复习概念'));
      await tester.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);
      expect(find.text('仅本页勾选，不会修改课表'), findsOneWidget);
      await tester.pumpWidget(_host(_node('checklist', _checks), tail: '继续生成'));
      await tester.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);
      await tester.tap(find.text('复习概念'));
      await tester.pumpAndSettle();
      expect(find.text('0 / 2'), findsOneWidget);
      await tester.tap(find.text('完成练习'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_host(_node('checklist', _checks, 'b')));
      await tester.pumpAndSettle();
      expect(find.text('0 / 2'), findsOneWidget);
    },
  );

  testWidgets('tabs show selected rich body and reset only on new signature', (
    tester,
  ) async {
    await tester.pumpWidget(_host(_node('tabs', _tabs)));
    expect(find.text('先复习基础概念', findRichText: true), findsOneWidget);
    await tester.tap(find.text('明天'));
    await tester.pumpAndSettle();
    expect(find.text('再完成练习', findRichText: true), findsOneWidget);
    expect(find.text('先复习基础概念', findRichText: true), findsNothing);
    await tester.pumpWidget(_host(_node('tabs', _tabs), tail: '新的文字'));
    await tester.pumpAndSettle();
    expect(find.text('再完成练习', findRichText: true), findsOneWidget);
    await tester.pumpWidget(_host(_node('tabs', _tabs, 'b')));
    await tester.pumpAndSettle();
    expect(find.text('先复习基础概念', findRichText: true), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('rich styles remain readable in $brightness', (tester) async {
      await tester.pumpWidget(
        _host(
          _node('rich', {
            'runs': [
              for (final style in [
                'body',
                'strong',
                'accent',
                'positive',
                'warning',
                'muted',
                'code',
              ])
                {'text': '$style ', 'style': style},
            ],
          }),
          brightness: brightness,
        ),
      );
      final text = tester.widget<Text>(
        find.byKey(const ValueKey('ai-rich-runs')),
      );
      final spans = (text.textSpan! as TextSpan).children!.cast<TextSpan>();
      expect(spans.length, 7);
      expect(spans.elementAt(1).style!.fontWeight, FontWeight.w700);
      expect(spans.last.style!.fontFamily, 'monospace');
      final palette = P2Palette(
        seed: const Color(p2DefaultSeed),
        brightness: brightness,
      );
      for (final span in spans) {
        final l1 = span.style!.color!.computeLuminance();
        final l2 = palette.surface.computeLuminance();
        final contrast = l1 > l2
            ? (l1 + .05) / (l2 + .05)
            : (l2 + .05) / (l1 + .05);
        expect(contrast, greaterThanOrEqualTo(4.5));
      }
    });

    for (final reduced in [false, true]) {
      testWidgets(
        '320dp 2x $brightness reduced=$reduced has finite local controls',
        (tester) async {
          tester.view.physicalSize = const Size(320, 1800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final node = _node('tabs', {
            'items': [
              for (var i = 0; i < 4; i++)
                {'label': '学习安排与详细说明 $i', 'body': '**复习重点**：先阅读笔记，再完成练习。'},
            ],
          });
          await tester.pumpWidget(
            _host(
              node,
              scale: 2,
              brightness: brightness,
              reduceMotion: reduced,
            ),
          );
          await tester.tap(find.text('学习安排与详细说明 3'));
          await tester.pumpAndSettle(const Duration(milliseconds: 50));
          expect(tester.takeException(), isNull);
          expect(tester.binding.hasScheduledFrame, isFalse);
          for (final button in tester.widgetList<OutlinedButton>(
            find.byType(OutlinedButton),
          )) {
            expect(
              tester.getSize(find.byWidget(button)).height,
              greaterThanOrEqualTo(44),
            );
          }
          await tester.pumpWidget(
            _host(
              _node('checklist', _checks),
              scale: 2,
              brightness: brightness,
              reduceMotion: reduced,
            ),
          );
          await tester.tap(find.text('复习概念'));
          await tester.pumpAndSettle();
          expect(find.text('1 / 2'), findsOneWidget);
          expect(tester.takeException(), isNull);
          expect(tester.binding.hasScheduledFrame, isFalse);
          expect(find.byType(Scrollable), findsOneWidget);
        },
      );
    }
  }
}
