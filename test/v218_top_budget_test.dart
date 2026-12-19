import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_top_blur.dart';

void main() {
  testWidgets(
    'top backdrop never creates an unbounded bank of Gaussian filters',
    (t) async {
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 160,
              child: P2ProgressiveTopBackdrop(fullBlurEnd: 60),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final filters = find.descendant(
        of: find.byKey(const Key('p2-top-blur')),
        matching: find.byType(BackdropFilter),
      );
      expect(filters.evaluate().length, lessThanOrEqualTo(8));
      expect(t.takeException(), isNull);
    },
  );
}
