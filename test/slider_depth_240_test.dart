import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_slider_text.dart';

void main() {
  testWidgets(
    'rapid focus changes keep two layers at most and stop filtering at rest',
    (t) async {
      String value = '快速';
      late StateSetter change;
      await t.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (c, set) {
              change = set;
              return Center(
                child: SizedBox(
                  width: 260,
                  child: P2SliderText(
                    value,
                    style: const TextStyle(fontSize: 25),
                  ),
                ),
              );
            },
          ),
        ),
      );
      change(() => value = '轻量思考');
      await t.pump();
      await t.pump(const Duration(milliseconds: 70));
      expect(find.byType(ImageFiltered), findsNWidgets(2));
      change(() => value = '深度思考');
      await t.pump();
      expect(
        find.byType(ImageFiltered).evaluate().length,
        lessThanOrEqualTo(2),
      );
      await t.pumpAndSettle();
      expect(find.byType(ImageFiltered), findsNothing);
      expect(find.text('深度思考'), findsOneWidget);
      expect(t.binding.transientCallbackCount, 0);
    },
  );
  testWidgets('continuous numeric updates stay sharp while dragging', (
    t,
  ) async {
    for (final value in ['1.0×', '1.8×', '2.6×']) {
      await t.pumpWidget(
        MaterialApp(home: P2SliderText(value, animateChanges: false)),
      );
      expect(find.byType(ImageFiltered), findsNothing);
    }
  });
}
