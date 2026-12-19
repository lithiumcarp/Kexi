import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_budget.dart';
import 'package:ruqiclass_p0/ai/ai_controls.dart';

void main() {
  testWidgets(
    'quota ring updates to remaining percentage without percent sign',
    (t) async {
      final amount = ValueNotifier(aiBudgetNanos);
      var opened = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ValueListenableBuilder<int>(
                valueListenable: amount,
                builder: (_, remaining, _) => AiQuotaButton(
                  remaining: remaining,
                  onPressed: () => opened++,
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('100'), findsOneWidget);
      amount.value = aiBudgetNanos ~/ 2;
      await t.pumpAndSettle();
      expect(find.text('50'), findsOneWidget);
      expect(find.text('50%'), findsNothing);
      await t.tap(find.byTooltip('查看今日额度'));
      expect(opened, 1);
      amount.value = -1;
      await t.pumpAndSettle();
      expect(find.text('0'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      amount.dispose();
    },
  );
}
