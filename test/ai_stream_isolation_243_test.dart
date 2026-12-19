import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_page.dart';
import 'package:ruqiclass_p0/ai/ai_chat_text.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';
import 'package:ruqiclass_p0/domain/models.dart';

class LocalStream extends AiController {
  LocalStream() : super(key: 'local-test-only') {
    ready = consent = busy = true;
    timetableName = '本地固定流';
    messages.add(AiMessage('user', '请总结课程'));
  }
  void emit(String value) {
    draft = value;
    phase = '正在生成';
    notifyListeners();
  }

  void finish() {
    messages.add(AiMessage('assistant', draft));
    busy = false;
    draft = '';
    notifyListeners();
  }
}

void main() {
  testWidgets(
    '2000 character local stream leaves controls stable and respects manual scrolling',
    (t) async {
      final ai = LocalStream();
      final schedule = AiScheduleContext(ScheduleSnapshot(), 'test', '本地固定流');
      await t.pumpWidget(
        MaterialApp(
          home: AiPage(ai: ai, contextProvider: () => schedule),
        ),
      );
      await t.pumpAndSettle();
      final input = t.widget<TextField>(find.byKey(const Key('ai-input')));
      final header = t.widget<Text>(find.text('课汐助手'));
      final full = List.generate(
        100,
        (i) => '课程安排$i：先预习，再复习，保持自己的节奏。\n',
      ).join();
      for (var i = 100; i < full.length; i += 100) {
        ai.emit(full.substring(0, i));
        await t.pump(const Duration(milliseconds: 65));
      }
      expect(
        identical(
          t.widget<TextField>(find.byKey(const Key('ai-input'))),
          input,
        ),
        isTrue,
      );
      expect(identical(t.widget<Text>(find.text('课汐助手')), header), isTrue);
      final scrollFinder = find.byKey(const Key('ai-chat-scroll'));
      await t.drag(scrollFinder, const Offset(0, 240));
      await t.pumpAndSettle();
      final scroll = t.widget<ListView>(scrollFinder).controller!;
      final reading = scroll.offset;
      expect(scroll.position.extentAfter, greaterThan(24));
      ai.emit(full);
      await t.pumpAndSettle();
      expect(scroll.offset, closeTo(reading, .1));
      ai.finish();
      await t.pumpAndSettle();
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await t.pumpAndSettle();
      expect(
        t
            .widgetList<AiChatText>(find.byType(AiChatText))
            .any((w) => w.text == full),
        isTrue,
      );
      expect(
        t.getRect(find.byType(AiChatText).last).bottom,
        lessThan(t.getRect(find.byKey(const Key('ai-composer-glass'))).top),
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      ai.dispose();
    },
  );
}
