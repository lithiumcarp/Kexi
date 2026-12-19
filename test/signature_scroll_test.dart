import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_scroll.dart';

void main() {
  test('signature defaults empty, roundtrips, clears and validates length', () {
    expect(
      LocalPreferences.fromJson(const LocalPreferences().toJson()).signature,
      '',
    );
    final saved = const LocalPreferences().copyWith(signature: '每一天，向前一步');
    expect(LocalPreferences.fromJson(saved.toJson()).signature, '每一天，向前一步');
    expect(saved.copyWith(signature: '').signature, '');
    expect(
      () => saved.copyWith(signature: '长' * 81).validate(),
      throwsArgumentError,
    );
    expect(
      () => saved.copyWith(signature: '👨‍👩‍👧‍👦' * 80).validate(),
      returnsNormally,
    );
    expect(
      () => saved.copyWith(signature: '👨‍👩‍👧‍👦' * 81).validate(),
      throwsArgumentError,
    );
  });
  testWidgets('both edges bounce and settle, reduced motion stays clamped', (
    tester,
  ) async {
    for (final reduced in [false, true]) {
      final controller = ScrollController();
      await tester.pumpWidget(
        MaterialApp(
          scrollBehavior: const P2ScrollBehavior(),
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: Scaffold(
              body: ListView(
                controller: controller,
                children: const [SizedBox(height: 1200)],
              ),
            ),
          ),
        ),
      );
      await tester.timedDrag(
        find.byType(ListView),
        const Offset(0, 190),
        const Duration(seconds: 1),
      );
      await tester.pump();
      expect(controller.offset, reduced ? 0 : lessThan(0));
      await tester.pumpAndSettle();
      expect(controller.offset, closeTo(0, .5));
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pump();
      await tester.timedDrag(
        find.byType(ListView),
        const Offset(0, -190),
        const Duration(seconds: 1),
      );
      await tester.pump();
      expect(
        controller.offset,
        reduced
            ? controller.position.maxScrollExtent
            : greaterThan(controller.position.maxScrollExtent),
      );
      await tester.pumpAndSettle();
      expect(
        controller.offset,
        closeTo(controller.position.maxScrollExtent, .5),
      );
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    }
  });
}
