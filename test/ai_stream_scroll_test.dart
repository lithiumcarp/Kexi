import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_page.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/ai/ai_chat_text.dart';
import 'package:ruqiclass_p0/domain/models.dart';

class VisualAi extends AiController {
  void feed(String text) {
    draft = text;
    busy = true;
    notifyListeners();
  }

  void finish() {
    busy = false;
    notifyListeners();
  }
}

void main() {
  testWidgets(
    'streaming does not steal user scrolling or add per-message edit scrollables',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final ai = VisualAi()
        ..ready = true
        ..consent = true;
      ai.messages.add(
        AiMessage('user', List.generate(60, (i) => '上下文第 $i 行').join('\n')),
      );
      ai.feed('第一段内容');
      await t.pumpWidget(
        MaterialApp(
          home: AiPage(
            ai: ai,
            contextProvider: () =>
                AiScheduleContext(ScheduleSnapshot(), 'test', '测试'),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 300));
      await t.pump();
      expect(find.byType(SelectableText), findsNothing);
      expect(find.byType(EditableText), findsOneWidget);
      final list = find.byKey(const Key('ai-chat-scroll'));
      final scroll = t.widget<ListView>(list).controller!;
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await t.pump();
      final g = await t.startGesture(const Offset(190, 440));
      await g.moveBy(const Offset(0, 180));
      await t.pump();
      final before = scroll.offset;
      for (var i = 0; i < 8; i++) {
        ai.feed('第一段内容${'继续生成内容' * i}');
        await t.pump(const Duration(milliseconds: 70));
      }
      expect(scroll.offset, lessThanOrEqualTo(before + 1));
      await g.up();
      ai.finish();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      ai.dispose();
    },
  );
  testWidgets('suffix fade keeps text intact and settles with no blur layer', (
    t,
  ) async {
    final text = ValueNotifier('**第一段**');
    await t.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<String>(
          valueListenable: text,
          builder: (_, value, _) => AiChatText(
            text: value,
            streaming: true,
            style: const TextStyle(color: Colors.black),
          ),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 200));
    text.value = '**第一段** 新内容';
    await t.pump();
    final body = find.byType(AiChatText);
    expect(
      find.descendant(of: body, matching: find.byType(ImageFiltered)),
      findsNothing,
    );
    await t.pumpAndSettle();
    final rich = t.widget<Text>(
      find.descendant(of: body, matching: find.byType(Text)),
    );
    expect(rich.textSpan!.toPlainText(), '第一段 新内容');
    expect(t.binding.hasScheduledFrame, isFalse);
    await t.pumpWidget(const SizedBox());
    text.dispose();
  });
}
