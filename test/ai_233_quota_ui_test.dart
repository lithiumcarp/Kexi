import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_quota_panel.dart';

class UiBudget extends AiController {
  UiBudget(this.clock) : super(now: () => clock.value);
  final ValueNotifier<DateTime> clock;
  int refreshes = 0;
  @override
  Future<void> refreshBudget() async {
    refreshes++;
    notifyListeners();
  }
}

void main() {
  testWidgets(
    'quota panel shows exact percentages and derived reset time without money',
    (t) async {
      final now = ValueNotifier(DateTime.utc(2026, 10, 18, 15, 59));
      final ai = UiBudget(now)
        ..spent = 125000000
        ..weekSpent = 550000000;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AiQuotaPanel(ai: ai)),
        ),
      );
      await t.pump();
      expect(find.text('50.00%'), findsNWidgets(2));
      expect(find.textContaining('1 分钟'), findsNWidgets(2));
      expect(find.textContaining(r'$'), findsNothing);
      now.value = DateTime.utc(2026, 10, 18, 16);
      await t.pump(const Duration(minutes: 1));
      await t.pump();
      expect(find.textContaining('24 小时 0 分钟'), findsOneWidget);
      expect(find.textContaining('7 天 0 小时 0 分钟'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      final count = ai.refreshes;
      await t.pump(const Duration(minutes: 2));
      expect(ai.refreshes, count);
      ai.dispose();
      now.dispose();
    },
  );
}
