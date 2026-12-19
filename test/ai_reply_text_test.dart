import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_reply_text.dart';

void main() {
  test(
    'basic markdown becomes readable text without changing stored reply',
    () {
      final raw = '## 安排\n- **数学**：`09:00`\n```dart\nprint(1);\n```';
      final span = aiReplySpan(raw);
      expect(span.toPlainText(), contains('安排\n• 数学：09:00'));
      expect(span.toPlainText(), contains('print(1);'));
      expect(span.toPlainText(), isNot(contains('**')));
      expect(raw, contains('**数学**'));
    },
  );
  test('unmatched markers are preserved as text', () {
    expect(aiReplySpan('x ** incomplete').toPlainText(), 'x ** incomplete');
  });
}
