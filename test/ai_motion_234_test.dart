import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_chat_text.dart';
import 'package:ruqiclass_p0/ai/ai_activity_indicator.dart';

Widget host(Widget child, {bool reduced = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Scaffold(body: child),
  ),
);

Widget reply(String text, {bool streaming = true, bool user = false}) =>
    AiChatText(
      key: const ValueKey('reply'),
      text: text,
      style: const TextStyle(color: Colors.black, fontSize: 16),
      streaming: streaming,
      user: user,
    );

double alphaAt(WidgetTester tester, int character) {
  final rich = tester.widget<RichText>(
    find.descendant(
      of: find.byType(AiChatText),
      matching: find.byType(RichText),
    ),
  );
  var offset = 0;
  double? result;
  void visit(InlineSpan span, TextStyle parent) {
    if (span is! TextSpan) return;
    final style = parent.merge(span.style);
    final text = span.text ?? '';
    if (character >= offset && character < offset + text.length) {
      result = style.color?.a ?? 1;
    }
    offset += text.length;
    for (final child in span.children ?? const <InlineSpan>[]) {
      visit(child, style);
    }
  }

  visit(rich.text, const TextStyle(color: Colors.black));
  return result!;
}

void main() {
  testWidgets('thinking line shows a timer, settles once text streams', (
    tester,
  ) async {
    Widget line(bool thinking, int ms, {bool reduced = false}) => host(
      AiActivityIndicator(
        phase: '正在思考',
        elapsed: Duration(milliseconds: ms),
        thinking: thinking,
      ),
      reduced: reduced,
    );
    await tester.pumpWidget(line(true, 12300));
    expect(find.text('Thinking'), findsOneWidget);
    expect(find.text('12 秒'), findsOneWidget);
    await tester.pumpWidget(line(false, 12800));
    await tester.pumpAndSettle();
    expect(find.text('已思考 12 秒'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
    // Reduced motion: no repeating shimmer, so the tree settles.
    await tester.pumpWidget(line(true, 1000, reduced: true));
    await tester.pumpAndSettle();
    expect(find.text('Thinking'), findsOneWidget);
  });

  testWidgets(
    'a new completed reply arrives once while rebuilds stay settled',
    (tester) async {
      Widget complete() => host(
        const AiChatText(
          key: ValueKey('completed'),
          text: 'A completed reply',
          style: TextStyle(color: Colors.black),
          animateArrival: true,
        ),
      );
      await tester.pumpWidget(complete());
      expect(alphaAt(tester, 0), lessThan(1));
      await tester.pumpAndSettle();
      expect(alphaAt(tester, 0), 1);
      await tester.pumpWidget(complete());
      expect(alphaAt(tester, 0), 1);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets('markdown remains styled through stream completion', (
    tester,
  ) async {
    await tester.pumpWidget(host(reply('# Plan\n- **Math** and `code`')));
    await tester.pump(const Duration(milliseconds: 65));
    await tester.pumpWidget(host(reply('# Plan\n- **Math** and `code`\nNext')));
    await tester.pumpAndSettle();
    final rich = tester.widget<RichText>(
      find.descendant(
        of: find.byType(AiChatText),
        matching: find.byType(RichText),
      ),
    );
    expect(rich.text.toPlainText(), 'Plan\n• Math and code\nNext');
    final styles = <TextStyle?>[];
    void visit(InlineSpan span) {
      if (span is! TextSpan) return;
      styles.add(span.style);
      for (final child in span.children ?? const <InlineSpan>[]) {
        visit(child);
      }
    }

    visit(rich.text);
    expect(styles.any((s) => s?.fontWeight == FontWeight.w700), isTrue);
    expect(styles.any((s) => s?.fontFamily == 'monospace'), isTrue);
    expect(find.byType(Scrollable), findsNothing);
    expect(find.byType(ImageFiltered), findsNothing);
  });

  testWidgets('rapid chunks preserve the previous partial fade', (
    tester,
  ) async {
    await tester.pumpWidget(host(reply('A')));
    await tester.pump(const Duration(milliseconds: 65));
    final before = alphaAt(tester, 0);
    expect(before, lessThan(1));
    await tester.pumpWidget(host(reply('AB')));
    expect(alphaAt(tester, 0), closeTo(before, .015));
    expect(alphaAt(tester, 1), lessThan(before));
    await tester.pump(const Duration(milliseconds: 65));
    final during = alphaAt(tester, 0);
    expect(during, greaterThan(before));
    expect(during, lessThan(1));
    await tester.pumpWidget(host(reply('ABC')));
    expect(alphaAt(tester, 0), closeTo(during, .015));
    await tester.pumpAndSettle();
    expect(alphaAt(tester, 2), 1);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('completed history and user paragraphs are immediately opaque', (
    tester,
  ) async {
    await tester.pumpWidget(host(reply('Old history', streaming: false)));
    expect(alphaAt(tester, 0), 1);
    await tester.pumpWidget(host(reply('**literal**', user: true)));
    expect(alphaAt(tester, 0), 1);
    final rich = tester.widget<RichText>(
      find.descendant(
        of: find.byType(AiChatText),
        matching: find.byType(RichText),
      ),
    );
    expect(rich.text.toPlainText(), '**literal**');
    expect(find.byType(Scrollable), findsNothing);
    expect(find.byType(ImageFiltered), findsNothing);
  });

  testWidgets('reduced motion stops pending fades and future streaming', (
    tester,
  ) async {
    await tester.pumpWidget(host(reply('A')));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pumpWidget(host(reply('AB'), reduced: true));
    expect(alphaAt(tester, 0), 1);
    expect(alphaAt(tester, 1), 1);
    expect(tester.binding.transientCallbackCount, 0);
  });
}
